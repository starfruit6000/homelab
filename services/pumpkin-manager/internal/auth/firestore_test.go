package auth

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

func TestFirestoreAuthorizer(t *testing.T) {
	var lastPath string
	var lastAuth string

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		lastPath = r.RequestURI
		lastAuth = r.Header.Get("Authorization")

		switch r.URL.Path {
		case "/v1/projects/gcp-pumpkin/databases/(default)/documents/players/player@example.com":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"name":"projects/gcp-pumpkin/databases/(default)/documents/players/player@example.com","fields":{"enabled":{"booleanValue":true}}}`))
		case "/v1/projects/gcp-pumpkin/databases/(default)/documents/players/disabled@example.com":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"fields":{"enabled":{"booleanValue":false}}}`))
		case "/v1/projects/gcp-pumpkin/databases/(default)/documents/players/missing-field@example.com":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"fields":{"note":{"stringValue":"invited"}}}`))
		case "/v1/projects/gcp-pumpkin/databases/(default)/documents/players/wrong-type@example.com":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"fields":{"enabled":{"stringValue":"true"}}}`))
		case "/v1/projects/gcp-pumpkin/databases/(default)/documents/players/bad-json@example.com":
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{not-json`))
		case "/v1/projects/gcp-pumpkin/databases/(default)/documents/players/error500@example.com":
			w.WriteHeader(http.StatusInternalServerError)
			_, _ = w.Write([]byte(`{"error":{"message":"internal firestore failure"}}`))
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	defer srv.Close()

	authorizer, err := NewFirestoreAuthorizer(FirestoreAuthorizerOptions{
		Endpoint:   srv.URL,
		ProjectID:  "gcp-pumpkin",
		Database:   "(default)",
		Collection: "players",
		Token: func(context.Context) (string, error) {
			return "adc-token-123", nil
		},
		HTTPClient: srv.Client(),
		Timeout:    2 * time.Second,
	})
	if err != nil {
		t.Fatalf("NewFirestoreAuthorizer: %v", err)
	}

	t.Run("enabled true with case normalization", func(t *testing.T) {
		allowed, err := authorizer.IsAllowed(context.Background(), "  Player@Example.COM ")
		if err != nil {
			t.Fatalf("IsAllowed returned error: %v", err)
		}
		if !allowed {
			t.Fatalf("IsAllowed = false, want true")
		}
		if lastAuth != "Bearer adc-token-123" {
			t.Errorf("Authorization = %q, want Bearer adc-token-123", lastAuth)
		}
		wantPath := "/v1/projects/gcp-pumpkin/databases/(default)/documents/players/player@example.com"
		if lastPath != wantPath {
			t.Errorf("request path = %q, want %q", lastPath, wantPath)
		}
	})

	t.Run("enabled false denied", func(t *testing.T) {
		allowed, err := authorizer.IsAllowed(context.Background(), "disabled@example.com")
		if err != nil {
			t.Fatalf("IsAllowed returned error: %v", err)
		}
		if allowed {
			t.Fatalf("IsAllowed = true, want false")
		}
	})

	t.Run("404 missing doc denied", func(t *testing.T) {
		allowed, err := authorizer.IsAllowed(context.Background(), "unknown@example.com")
		if err != nil {
			t.Fatalf("IsAllowed returned error: %v", err)
		}
		if allowed {
			t.Fatalf("IsAllowed = true, want false")
		}
	})

	t.Run("missing enabled field denied", func(t *testing.T) {
		allowed, err := authorizer.IsAllowed(context.Background(), "missing-field@example.com")
		if err != nil {
			t.Fatalf("IsAllowed returned error: %v", err)
		}
		if allowed {
			t.Fatalf("IsAllowed = true, want false")
		}
	})

	t.Run("non-boolean enabled field denied", func(t *testing.T) {
		allowed, err := authorizer.IsAllowed(context.Background(), "wrong-type@example.com")
		if err != nil {
			t.Fatalf("IsAllowed returned error: %v", err)
		}
		if allowed {
			t.Fatalf("IsAllowed = true, want false")
		}
	})

	t.Run("invalid json fails closed with error", func(t *testing.T) {
		allowed, err := authorizer.IsAllowed(context.Background(), "bad-json@example.com")
		if err == nil || allowed {
			t.Fatalf("got (%v, %v), want (false, non-nil error)", allowed, err)
		}
	})

	t.Run("http 500 fails closed with error", func(t *testing.T) {
		allowed, err := authorizer.IsAllowed(context.Background(), "error500@example.com")
		if err == nil || allowed {
			t.Fatalf("got (%v, %v), want (false, non-nil error)", allowed, err)
		}
	})

	t.Run("token provider failure fails closed", func(t *testing.T) {
		badTokAuth, err := NewFirestoreAuthorizer(FirestoreAuthorizerOptions{
			Endpoint:  srv.URL,
			ProjectID: "gcp-pumpkin",
			Token: func(context.Context) (string, error) {
				return "", errors.New("metadata server unavailable")
			},
			HTTPClient: srv.Client(),
		})
		if err != nil {
			t.Fatalf("NewFirestoreAuthorizer: %v", err)
		}
		allowed, err := badTokAuth.IsAllowed(context.Background(), "player@example.com")
		if err == nil || allowed {
			t.Fatalf("got (%v, %v), want (false, non-nil error)", allowed, err)
		}
	})

	t.Run("unreachable endpoint fails closed", func(t *testing.T) {
		deadSrv := httptest.NewServer(http.HandlerFunc(func(http.ResponseWriter, *http.Request) {}))
		deadURL := deadSrv.URL
		deadSrv.Close()

		deadAuth, err := NewFirestoreAuthorizer(FirestoreAuthorizerOptions{
			Endpoint:  deadURL,
			ProjectID: "gcp-pumpkin",
			Token: func(context.Context) (string, error) {
				return "adc-token-123", nil
			},
			Timeout: time.Second,
		})
		if err != nil {
			t.Fatalf("NewFirestoreAuthorizer: %v", err)
		}
		allowed, err := deadAuth.IsAllowed(context.Background(), "player@example.com")
		if err == nil || allowed {
			t.Fatalf("got (%v, %v), want (false, non-nil error)", allowed, err)
		}
	})
}
