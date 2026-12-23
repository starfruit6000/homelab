package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/api"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/auth"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/config"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/k8s"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/manager"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/mcprobe"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/ratelimit"
)

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{Level: slog.LevelInfo}))
	slog.SetDefault(logger)

	cfg, err := config.LoadFromEnv()
	if err != nil {
		logger.Error("invalid configuration", "err", err)
		os.Exit(1)
	}

	metadataTokens := k8s.NewMetadataTokenProvider()

	var kubeTokens k8s.TokenProvider
	switch {
	case cfg.KubeBearerToken != "":
		kubeTokens = k8s.StaticTokenProvider{BearerToken: cfg.KubeBearerToken}
	case cfg.KubeBearerTokenFile != "":
		kubeTokens = k8s.FileTokenProvider{Path: cfg.KubeBearerTokenFile}
	default:
		kubeTokens = metadataTokens
	}

	kubeClient, err := k8s.NewRESTClient(k8s.RESTClientOptions{
		BaseURL:    cfg.KubeAPIURL,
		CACertPEM:  cfg.KubeCACertPEM,
		CACertFile: cfg.KubeCACertFile,
		Tokens:     kubeTokens,
	})
	if err != nil {
		logger.Error("failed to initialize kubernetes client", "err", err)
		os.Exit(1)
	}

	playerAuthorizer, err := auth.NewFirestoreAuthorizer(auth.FirestoreAuthorizerOptions{
		Endpoint:   cfg.FirestoreEndpoint,
		ProjectID:  cfg.FirestoreProjectID,
		Database:   cfg.FirestoreDatabase,
		Collection: cfg.FirestorePlayersCollection,
		Token:      metadataTokens.Token,
	})
	if err != nil {
		logger.Error("failed to initialize firestore player authorizer", "err", err)
		os.Exit(1)
	}

	prober := mcprobe.NewTCPProber(cfg.MCProbeTimeout)
	mgr := manager.New(cfg, kubeClient, prober, manager.Options{Logger: logger})

	oidcHTTP := &http.Client{Timeout: 5 * time.Second}
	playerVerifier := auth.NewOIDCVerifier(cfg.PlayerOIDCIssuer, cfg.PlayerOIDCAudience, oidcHTTP)
	schedulerVerifier := auth.NewOIDCVerifier(cfg.SchedulerOIDCIssuer, cfg.SchedulerOIDCAudience, oidcHTTP)
	limiter := ratelimit.New(cfg.StartRateLimitPerMinute, time.Minute, time.Now)

	apiServer := api.NewServer(cfg, api.Dependencies{
		Service:           mgr,
		PlayerVerifier:    playerVerifier,
		PlayerAuthorizer:  playerAuthorizer,
		SchedulerVerifier: schedulerVerifier,
		StartLimiter:      limiter,
		Logger:            logger,
	})

	httpServer := &http.Server{
		Addr:              ":" + cfg.Port,
		Handler:           apiServer,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       15 * time.Second,
		WriteTimeout:      30 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	errCh := make(chan error, 1)
	go func() {
		logger.Info("pumpkin-manager listening", "port", cfg.Port, "namespace", cfg.KubeNamespace)
		if err := httpServer.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errCh <- err
		}
		close(errCh)
	}()

	select {
	case err := <-errCh:
		if err != nil {
			logger.Error("http server exited with error", "err", err)
			os.Exit(1)
		}
	case <-ctx.Done():
		logger.Info("shutting down pumpkin-manager")
		shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		if err := httpServer.Shutdown(shutdownCtx); err != nil {
			logger.Error("graceful shutdown failed", "err", err)
			os.Exit(1)
		}
	}
}
