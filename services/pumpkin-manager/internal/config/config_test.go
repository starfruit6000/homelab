package config

import (
	"testing"
	"time"
)

func TestLoadValidAndDefaults(t *testing.T) {
	env := map[string]string{
		"KUBE_API_URL":            "https://gke.example.internal/",
		"PLAYER_OIDC_AUDIENCE":    "player-client-id.apps.googleusercontent.com",
		"ALLOWED_PLAYER_EMAILS":   " Alice@Example.com , bob@example.com , ",
		"SCHEDULER_OIDC_AUDIENCE": "https://pumpkin-manager-abc.run.app",
		"SCHEDULER_SA_EMAIL":      "Cleanup-SA@project.iam.gserviceaccount.com",
		"ALLOWED_WEB_ORIGIN":      "https://storage.googleapis.com/",
	}

	cfg, err := Load(func(k string) (string, bool) {
		v, ok := env[k]
		return v, ok
	})
	if err != nil {
		t.Fatalf("Load returned unexpected error: %v", err)
	}

	if cfg.Port != DefaultPort {
		t.Errorf("Port = %q, want %q", cfg.Port, DefaultPort)
	}
	if cfg.KubeAPIURL != "https://gke.example.internal" {
		t.Errorf("KubeAPIURL = %q, want trimmed URL", cfg.KubeAPIURL)
	}
	if cfg.KubeNamespace != DefaultNamespace {
		t.Errorf("KubeNamespace = %q, want %q", cfg.KubeNamespace, DefaultNamespace)
	}
	if cfg.MinecraftPort != DefaultMinecraftPort {
		t.Errorf("MinecraftPort = %d, want %d", cfg.MinecraftPort, DefaultMinecraftPort)
	}
	if cfg.StartupTimeout != DefaultStartupTimeout {
		t.Errorf("StartupTimeout = %v, want %v", cfg.StartupTimeout, DefaultStartupTimeout)
	}
	if cfg.SchedulerSAEmail != "cleanup-sa@project.iam.gserviceaccount.com" {
		t.Errorf("SchedulerSAEmail = %q, want lowercased", cfg.SchedulerSAEmail)
	}
	if cfg.AllowedWebOrigin != "https://storage.googleapis.com" {
		t.Errorf("AllowedWebOrigin = %q, want trimmed origin", cfg.AllowedWebOrigin)
	}
	if _, ok := cfg.AllowedPlayerEmails["alice@example.com"]; !ok {
		t.Errorf("expected normalized alice@example.com in AllowedPlayerEmails")
	}
	if _, ok := cfg.AllowedPlayerEmails["bob@example.com"]; !ok {
		t.Errorf("expected bob@example.com in AllowedPlayerEmails")
	}
	if len(cfg.AllowedPlayerEmails) != 2 {
		t.Errorf("len(AllowedPlayerEmails) = %d, want 2", len(cfg.AllowedPlayerEmails))
	}
}

func TestLoadValidationErrors(t *testing.T) {
	tests := []struct {
		name string
		env  map[string]string
	}{
		{
			name: "missing required fields",
			env:  map[string]string{},
		},
		{
			name: "invalid kube api url",
			env: map[string]string{
				"KUBE_API_URL":            "not-a-url",
				"PLAYER_OIDC_AUDIENCE":    "aud-player",
				"SCHEDULER_OIDC_AUDIENCE": "aud-sched",
				"SCHEDULER_SA_EMAIL":      "sched@example.com",
			},
		},
		{
			name: "invalid minecraft port",
			env: map[string]string{
				"KUBE_API_URL":            "https://gke.example.internal",
				"PLAYER_OIDC_AUDIENCE":    "aud-player",
				"SCHEDULER_OIDC_AUDIENCE": "aud-sched",
				"SCHEDULER_SA_EMAIL":      "sched@example.com",
				"MINECRAFT_PORT":          "70000",
			},
		},
		{
			name: "invalid duration",
			env: map[string]string{
				"KUBE_API_URL":            "https://gke.example.internal",
				"PLAYER_OIDC_AUDIENCE":    "aud-player",
				"SCHEDULER_OIDC_AUDIENCE": "aud-sched",
				"SCHEDULER_SA_EMAIL":      "sched@example.com",
				"STARTUP_TIMEOUT":         "nope",
			},
		},
		{
			name: "zero rate limit",
			env: map[string]string{
				"KUBE_API_URL":                "https://gke.example.internal",
				"PLAYER_OIDC_AUDIENCE":        "aud-player",
				"SCHEDULER_OIDC_AUDIENCE":     "aud-sched",
				"SCHEDULER_SA_EMAIL":          "sched@example.com",
				"START_RATE_LIMIT_PER_MINUTE": "0",
			},
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			_, err := Load(func(k string) (string, bool) {
				v, ok := tc.env[k]
				return v, ok
			})
			if err == nil {
				t.Fatalf("expected validation error, got nil")
			}
		})
	}
}

func TestLoadCustomDurations(t *testing.T) {
	env := map[string]string{
		"KUBE_API_URL":                "https://gke.example.internal",
		"PLAYER_OIDC_AUDIENCE":        "aud-player",
		"SCHEDULER_OIDC_AUDIENCE":     "aud-sched",
		"SCHEDULER_SA_EMAIL":          "sched@example.com",
		"STARTUP_TIMEOUT":             "8m",
		"STARTUP_GRACE_PERIOD":        "3m",
		"START_IN_FLIGHT_GRACE":       "45s",
		"ORPHAN_DELETION_THRESHOLD":   "7m",
		"MC_PROBE_TIMEOUT":            "1500ms",
		"START_RATE_LIMIT_PER_MINUTE": "10",
	}

	cfg, err := Load(func(k string) (string, bool) {
		v, ok := env[k]
		return v, ok
	})
	if err != nil {
		t.Fatalf("Load returned error: %v", err)
	}
	if cfg.StartupTimeout != 8*time.Minute || cfg.StartupGracePeriod != 3*time.Minute ||
		cfg.StartInFlightGrace != 45*time.Second || cfg.OrphanDeletionThreshold != 7*time.Minute ||
		cfg.MCProbeTimeout != 1500*time.Millisecond || cfg.StartRateLimitPerMinute != 10 {
		t.Fatalf("unexpected custom config values: %+v", cfg)
	}
}
