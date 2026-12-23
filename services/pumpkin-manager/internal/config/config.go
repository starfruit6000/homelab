package config

import (
	"errors"
	"fmt"
	"net/url"
	"os"
	"strconv"
	"strings"
	"time"
)

const (
	DefaultPort                       = "8080"
	DefaultNamespace                  = "gcp-pumpkin"
	DefaultStatefulSetName            = "pumpkin"
	DefaultPodLabelSelector           = "app.kubernetes.io/name=pumpkin"
	DefaultPublicServiceName          = "pumpkin-public"
	DefaultMinecraftPort              = 25565
	DefaultOIDCIssuer                 = "https://accounts.google.com"
	DefaultFirestoreDatabase          = "(default)"
	DefaultFirestorePlayersCollection = "players"
	DefaultFirestoreEndpoint          = "https://firestore.googleapis.com"
	DefaultStartupTimeout             = 10 * time.Minute
	DefaultStartupGracePeriod         = 5 * time.Minute
	DefaultStartInFlightGrace         = 30 * time.Second
	DefaultOrphanDeletionThreshold    = 5 * time.Minute
	DefaultMCProbeTimeout             = 2 * time.Second
	DefaultStartRateLimitPerMinute    = 6
)

// Config holds runtime configuration for the pumpkin-manager service.
type Config struct {
	Port string

	KubeAPIURL          string
	KubeNamespace       string
	KubeStatefulSetName string
	KubePodSelector     string
	KubePublicSvcName   string
	KubeCACertFile      string
	KubeCACertPEM       string
	KubeBearerToken     string
	KubeBearerTokenFile string

	MinecraftPort int

	PlayerOIDCIssuer   string
	PlayerOIDCAudience string

	FirestoreProjectID         string
	FirestoreDatabase          string
	FirestorePlayersCollection string
	FirestoreEndpoint          string

	SchedulerOIDCIssuer   string
	SchedulerOIDCAudience string
	SchedulerSAEmail      string

	AllowedWebOrigin string

	StartupTimeout          time.Duration
	StartupGracePeriod      time.Duration
	StartInFlightGrace      time.Duration
	OrphanDeletionThreshold time.Duration
	MCProbeTimeout          time.Duration
	StartRateLimitPerMinute int
}

// LoadFromEnv loads and validates service configuration from environment variables.
func LoadFromEnv() (Config, error) {
	return Load(os.LookupEnv)
}

// Load loads and validates configuration using the supplied environment lookup function.
func Load(lookup func(string) (string, bool)) (Config, error) {
	get := func(key, fallback string) string {
		if v, ok := lookup(key); ok {
			trimmed := strings.TrimSpace(v)
			if trimmed != "" {
				return trimmed
			}
		}
		return fallback
	}

	cfg := Config{
		Port:                       get("PORT", DefaultPort),
		KubeAPIURL:                 strings.TrimRight(get("KUBE_API_URL", ""), "/"),
		KubeNamespace:              get("KUBE_NAMESPACE", DefaultNamespace),
		KubeStatefulSetName:        get("KUBE_STATEFULSET_NAME", DefaultStatefulSetName),
		KubePodSelector:            get("KUBE_POD_LABEL_SELECTOR", DefaultPodLabelSelector),
		KubePublicSvcName:          get("KUBE_PUBLIC_SERVICE_NAME", DefaultPublicServiceName),
		KubeCACertFile:             get("KUBE_CA_CERT_FILE", ""),
		KubeCACertPEM:              get("KUBE_CA_CERT_PEM", ""),
		KubeBearerToken:            get("KUBE_BEARER_TOKEN", ""),
		KubeBearerTokenFile:        get("KUBE_BEARER_TOKEN_FILE", ""),
		PlayerOIDCIssuer:           strings.TrimRight(get("PLAYER_OIDC_ISSUER", DefaultOIDCIssuer), "/"),
		PlayerOIDCAudience:         get("PLAYER_OIDC_AUDIENCE", ""),
		FirestoreProjectID:         get("FIRESTORE_PROJECT_ID", ""),
		FirestoreDatabase:          get("FIRESTORE_DATABASE", DefaultFirestoreDatabase),
		FirestorePlayersCollection: get("FIRESTORE_PLAYERS_COLLECTION", DefaultFirestorePlayersCollection),
		FirestoreEndpoint:          strings.TrimRight(get("FIRESTORE_ENDPOINT", DefaultFirestoreEndpoint), "/"),
		SchedulerOIDCIssuer:        strings.TrimRight(get("SCHEDULER_OIDC_ISSUER", DefaultOIDCIssuer), "/"),
		SchedulerOIDCAudience:      get("SCHEDULER_OIDC_AUDIENCE", ""),
		SchedulerSAEmail:           strings.ToLower(get("SCHEDULER_SA_EMAIL", "")),
		AllowedWebOrigin:           strings.TrimRight(get("ALLOWED_WEB_ORIGIN", ""), "/"),
	}

	var err error
	if cfg.MinecraftPort, err = parseInt(get("MINECRAFT_PORT", strconv.Itoa(DefaultMinecraftPort)), "MINECRAFT_PORT"); err != nil {
		return Config{}, err
	}
	if cfg.StartRateLimitPerMinute, err = parseInt(get("START_RATE_LIMIT_PER_MINUTE", strconv.Itoa(DefaultStartRateLimitPerMinute)), "START_RATE_LIMIT_PER_MINUTE"); err != nil {
		return Config{}, err
	}
	if cfg.StartupTimeout, err = parseDuration(get("STARTUP_TIMEOUT", DefaultStartupTimeout.String()), "STARTUP_TIMEOUT"); err != nil {
		return Config{}, err
	}
	if cfg.StartupGracePeriod, err = parseDuration(get("STARTUP_GRACE_PERIOD", DefaultStartupGracePeriod.String()), "STARTUP_GRACE_PERIOD"); err != nil {
		return Config{}, err
	}
	if cfg.StartInFlightGrace, err = parseDuration(get("START_IN_FLIGHT_GRACE", DefaultStartInFlightGrace.String()), "START_IN_FLIGHT_GRACE"); err != nil {
		return Config{}, err
	}
	if cfg.OrphanDeletionThreshold, err = parseDuration(get("ORPHAN_DELETION_THRESHOLD", DefaultOrphanDeletionThreshold.String()), "ORPHAN_DELETION_THRESHOLD"); err != nil {
		return Config{}, err
	}
	if cfg.MCProbeTimeout, err = parseDuration(get("MC_PROBE_TIMEOUT", DefaultMCProbeTimeout.String()), "MC_PROBE_TIMEOUT"); err != nil {
		return Config{}, err
	}

	if err := cfg.Validate(); err != nil {
		return Config{}, err
	}
	return cfg, nil
}

// Validate verifies required fields and bounds.
func (c Config) Validate() error {
	var errs []error
	if c.KubeAPIURL == "" {
		errs = append(errs, errors.New("KUBE_API_URL is required"))
	} else if u, err := url.Parse(c.KubeAPIURL); err != nil || (u.Scheme != "https" && u.Scheme != "http") || u.Host == "" {
		errs = append(errs, errors.New("KUBE_API_URL must be a valid http(s) URL"))
	}
	if c.PlayerOIDCAudience == "" {
		errs = append(errs, errors.New("PLAYER_OIDC_AUDIENCE is required"))
	}
	if c.FirestoreProjectID == "" {
		errs = append(errs, errors.New("FIRESTORE_PROJECT_ID is required"))
	}
	if c.FirestoreDatabase == "" {
		errs = append(errs, errors.New("FIRESTORE_DATABASE is required"))
	}
	if c.FirestorePlayersCollection == "" {
		errs = append(errs, errors.New("FIRESTORE_PLAYERS_COLLECTION is required"))
	}
	if c.FirestoreEndpoint == "" {
		errs = append(errs, errors.New("FIRESTORE_ENDPOINT is required"))
	} else if u, err := url.Parse(c.FirestoreEndpoint); err != nil || (u.Scheme != "https" && u.Scheme != "http") || u.Host == "" {
		errs = append(errs, errors.New("FIRESTORE_ENDPOINT must be a valid http(s) URL"))
	}
	if c.SchedulerOIDCAudience == "" {
		errs = append(errs, errors.New("SCHEDULER_OIDC_AUDIENCE is required"))
	}
	if c.SchedulerSAEmail == "" {
		errs = append(errs, errors.New("SCHEDULER_SA_EMAIL is required"))
	}
	if c.MinecraftPort < 1 || c.MinecraftPort > 65535 {
		errs = append(errs, errors.New("MINECRAFT_PORT must be between 1 and 65535"))
	}
	if c.StartRateLimitPerMinute < 1 {
		errs = append(errs, errors.New("START_RATE_LIMIT_PER_MINUTE must be >= 1"))
	}
	if c.StartupTimeout <= 0 {
		errs = append(errs, errors.New("STARTUP_TIMEOUT must be > 0"))
	}
	if c.StartupGracePeriod < 0 {
		errs = append(errs, errors.New("STARTUP_GRACE_PERIOD must be >= 0"))
	}
	if c.StartInFlightGrace < 0 {
		errs = append(errs, errors.New("START_IN_FLIGHT_GRACE must be >= 0"))
	}
	if c.OrphanDeletionThreshold <= 0 {
		errs = append(errs, errors.New("ORPHAN_DELETION_THRESHOLD must be > 0"))
	}
	if c.MCProbeTimeout <= 0 {
		errs = append(errs, errors.New("MC_PROBE_TIMEOUT must be > 0"))
	}
	if c.AllowedWebOrigin != "" {
		if u, err := url.Parse(c.AllowedWebOrigin); err != nil || (u.Scheme != "https" && u.Scheme != "http") || u.Host == "" {
			errs = append(errs, errors.New("ALLOWED_WEB_ORIGIN must be a valid http(s) origin"))
		}
	}
	return errors.Join(errs...)
}

func parseInt(raw, name string) (int, error) {
	v, err := strconv.Atoi(raw)
	if err != nil {
		return 0, fmt.Errorf("%s: invalid integer %q: %w", name, raw, err)
	}
	return v, nil
}

func parseDuration(raw, name string) (time.Duration, error) {
	d, err := time.ParseDuration(raw)
	if err != nil {
		return 0, fmt.Errorf("%s: invalid duration %q: %w", name, raw, err)
	}
	return d, nil
}
