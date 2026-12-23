package api

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/auth"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/config"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/manager"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/ratelimit"
)

// Service defines the manager operations exposed by the HTTP API.
type Service interface {
	Status(ctx context.Context) (manager.StatusResponse, error)
	Start(ctx context.Context) (int, manager.StatusResponse, error)
	Cleanup(ctx context.Context) (manager.CleanupResponse, error)
}

// Server wraps HTTP routing, authentication, authorization, CORS, and rate limiting.
type Server struct {
	cfg               config.Config
	svc               Service
	playerVerifier    auth.Verifier
	playerAuthorizer  auth.PlayerAuthorizer
	schedulerVerifier auth.Verifier
	startLimiter      *ratelimit.Limiter
	logger            *slog.Logger
	handler           http.Handler
}

// Dependencies holds the runtime collaborators for Server.
type Dependencies struct {
	Service           Service
	PlayerVerifier    auth.Verifier
	PlayerAuthorizer  auth.PlayerAuthorizer
	SchedulerVerifier auth.Verifier
	StartLimiter      *ratelimit.Limiter
	Logger            *slog.Logger
}

// NewServer constructs an HTTP Server implementing all pumpkin-manager endpoints.
func NewServer(cfg config.Config, deps Dependencies) *Server {
	logger := deps.Logger
	if logger == nil {
		logger = slog.Default()
	}
	limiter := deps.StartLimiter
	if limiter == nil {
		limiter = ratelimit.New(cfg.StartRateLimitPerMinute, time.Minute, time.Now)
	}

	s := &Server{
		cfg:               cfg,
		svc:               deps.Service,
		playerVerifier:    deps.PlayerVerifier,
		playerAuthorizer:  deps.PlayerAuthorizer,
		schedulerVerifier: deps.SchedulerVerifier,
		startLimiter:      limiter,
		logger:            logger,
	}

	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", s.handleHealthz)
	mux.HandleFunc("GET /v1/status", s.handleStatus)
	mux.HandleFunc("POST /v1/start", s.handleStart)
	mux.HandleFunc("POST /internal/cleanup", s.handleCleanup)

	s.handler = s.withSecurityAndCORS(mux)
	return s
}

// ServeHTTP dispatches HTTP requests through middleware and routes.
func (s *Server) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	s.handler.ServeHTTP(w, r)
}

func (s *Server) withSecurityAndCORS(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Add("Vary", "Origin")

		origin := strings.TrimRight(r.Header.Get("Origin"), "/")
		if s.cfg.AllowedWebOrigin != "" && origin == s.cfg.AllowedWebOrigin {
			w.Header().Set("Access-Control-Allow-Origin", s.cfg.AllowedWebOrigin)
			w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
			w.Header().Set("Access-Control-Allow-Headers", "Authorization, Content-Type")
			w.Header().Set("Access-Control-Max-Age", "600")
		}

		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}

		next.ServeHTTP(w, r)
	})
}

func (s *Server) handleHealthz(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func (s *Server) handleStatus(w http.ResponseWriter, r *http.Request) {
	if _, ok := s.authenticatePlayer(w, r); !ok {
		return
	}

	status, err := s.svc.Status(r.Context())
	if err != nil {
		writeError(w, http.StatusServiceUnavailable, "service_unavailable", "Unable to check server status right now. Please try again shortly.")
		return
	}
	writeJSON(w, http.StatusOK, status)
}

func (s *Server) handleStart(w http.ResponseWriter, r *http.Request) {
	claims, ok := s.authenticatePlayer(w, r)
	if !ok {
		return
	}

	if !s.startLimiter.Allow(claims.Email) {
		s.logger.Warn("rate limit exceeded for start request", "email", claims.Email)
		writeError(w, http.StatusTooManyRequests, "rate_limited", "Too many start requests. Please wait a minute before trying again.")
		return
	}

	code, status, err := s.svc.Start(r.Context())
	if err != nil {
		switch {
		case errors.Is(err, manager.ErrEndpointTearingDown):
			writeError(w, http.StatusConflict, "endpoint_tearing_down", "Previous public endpoint is still finishing cleanup. Please retry shortly.")
		case errors.Is(err, manager.ErrFailedStartupAwaitingCleanup):
			writeError(w, http.StatusConflict, "startup_failed_awaiting_cleanup", "Previous startup attempt did not complete and is awaiting automatic cleanup. Please try again shortly.")
		default:
			writeError(w, http.StatusServiceUnavailable, "service_unavailable", "Unable to start the server right now. Please try again shortly.")
		}
		return
	}

	s.logger.Info("player start request handled", "email", claims.Email, "status", code, "state", status.State)
	writeJSON(w, code, status)
}

func (s *Server) handleCleanup(w http.ResponseWriter, r *http.Request) {
	claims, ok := s.authenticateScheduler(w, r)
	if !ok {
		return
	}

	res, err := s.svc.Cleanup(r.Context())
	if err != nil {
		writeError(w, http.StatusServiceUnavailable, "service_unavailable", "Unable to run cleanup right now.")
		return
	}

	s.logger.Info("scheduler cleanup completed", "email", claims.Email, "action", res.Action, "reason", res.Reason)
	writeJSON(w, http.StatusOK, res)
}

func (s *Server) authenticatePlayer(w http.ResponseWriter, r *http.Request) (auth.Claims, bool) {
	rawToken, ok := extractBearerToken(r)
	if !ok {
		writeError(w, http.StatusUnauthorized, "unauthorized", "Authentication required.")
		return auth.Claims{}, false
	}

	claims, err := s.playerVerifier.Verify(r.Context(), rawToken)
	if err != nil {
		switch {
		case errors.Is(err, auth.ErrAudienceMismatch), errors.Is(err, auth.ErrEmailNotVerified):
			writeError(w, http.StatusForbidden, "forbidden", "Access denied.")
		default:
			writeError(w, http.StatusUnauthorized, "unauthorized", "Invalid or expired credentials.")
		}
		return auth.Claims{}, false
	}

	if s.playerAuthorizer == nil {
		s.logger.Error("player authorizer is not configured")
		writeError(w, http.StatusServiceUnavailable, "service_unavailable", "Unable to verify player access right now. Please try again shortly.")
		return auth.Claims{}, false
	}

	allowed, err := s.playerAuthorizer.IsAllowed(r.Context(), claims.Email)
	if err != nil {
		s.logger.Error("player authorization lookup failed", "email", claims.Email, "err", err)
		writeError(w, http.StatusServiceUnavailable, "service_unavailable", "Unable to verify player access right now. Please try again shortly.")
		return auth.Claims{}, false
	}
	if !allowed {
		s.logger.Warn("player denied by allowlist", "email", claims.Email)
		writeError(w, http.StatusForbidden, "forbidden", "Your account is not invited to manage this server.")
		return auth.Claims{}, false
	}

	return claims, true
}

func (s *Server) authenticateScheduler(w http.ResponseWriter, r *http.Request) (auth.Claims, bool) {
	rawToken, ok := extractBearerToken(r)
	if !ok {
		writeError(w, http.StatusUnauthorized, "unauthorized", "Authentication required.")
		return auth.Claims{}, false
	}

	claims, err := s.schedulerVerifier.Verify(r.Context(), rawToken)
	if err != nil {
		switch {
		case errors.Is(err, auth.ErrAudienceMismatch), errors.Is(err, auth.ErrEmailNotVerified):
			writeError(w, http.StatusForbidden, "forbidden", "Access denied.")
		default:
			writeError(w, http.StatusUnauthorized, "unauthorized", "Invalid or expired credentials.")
		}
		return auth.Claims{}, false
	}

	if claims.Email != s.cfg.SchedulerSAEmail {
		s.logger.Warn("scheduler endpoint denied for non-scheduler identity", "email", claims.Email)
		writeError(w, http.StatusForbidden, "forbidden", "Access denied.")
		return auth.Claims{}, false
	}

	return claims, true
}

func extractBearerToken(r *http.Request) (string, bool) {
	hdr := strings.TrimSpace(r.Header.Get("Authorization"))
	if len(hdr) < 8 || !strings.EqualFold(hdr[:7], "Bearer ") {
		return "", false
	}
	token := strings.TrimSpace(hdr[7:])
	if token == "" {
		return "", false
	}
	return token, true
}

func writeJSON(w http.ResponseWriter, status int, payload any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(payload)
}

func writeError(w http.ResponseWriter, status int, code, message string) {
	writeJSON(w, status, map[string]string{
		"error":   code,
		"message": message,
	})
}
