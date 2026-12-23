package api

import (
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"math/big"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/auth"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/config"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/k8s"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/manager"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/ratelimit"
)

type countingKube struct {
	calls atomic.Int32
	sts   *k8s.StatefulSet
	svc   *k8s.Service
	err   error
}

func (c *countingKube) GetStatefulSet(context.Context, string, string) (*k8s.StatefulSet, error) {
	c.calls.Add(1)
	if c.err != nil {
		return nil, c.err
	}
	return c.sts, nil
}
func (c *countingKube) ScaleStatefulSet(_ context.Context, _, _ string, replicas int32) error {
	c.calls.Add(1)
	if c.err != nil {
		return c.err
	}
	r := replicas
	c.sts.Spec.Replicas = &r
	return nil
}
func (c *countingKube) ListPods(context.Context, string, string) ([]k8s.Pod, error) {
	c.calls.Add(1)
	if c.err != nil {
		return nil, c.err
	}
	return nil, nil
}
func (c *countingKube) GetService(context.Context, string, string) (*k8s.Service, error) {
	c.calls.Add(1)
	if c.err != nil {
		return nil, c.err
	}
	if c.svc == nil {
		return nil, k8s.ErrNotFound
	}
	return c.svc, nil
}
func (c *countingKube) CreateService(_ context.Context, _ string, svc *k8s.Service) (*k8s.Service, error) {
	c.calls.Add(1)
	if c.err != nil {
		return nil, c.err
	}
	svc.Metadata.UID = "uid-1"
	c.svc = svc
	return svc, nil
}
func (c *countingKube) DeleteService(context.Context, string, string, string) error {
	c.calls.Add(1)
	if c.err != nil {
		return c.err
	}
	c.svc = nil
	return nil
}

type okProber struct{}

func (okProber) Probe(context.Context, string, int) error { return nil }

type jwtIssuer struct {
	server *httptest.Server
	priv   *rsa.PrivateKey
}

func newJWTIssuer(t *testing.T) *jwtIssuer {
	t.Helper()
	priv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate rsa key: %v", err)
	}
	ji := &jwtIssuer{priv: priv}
	mux := http.NewServeMux()
	mux.HandleFunc("/.well-known/openid-configuration", func(w http.ResponseWriter, r *http.Request) {
		_ = json.NewEncoder(w).Encode(map[string]string{
			"issuer":   ji.server.URL,
			"jwks_uri": ji.server.URL + "/jwks",
		})
	})
	mux.HandleFunc("/jwks", func(w http.ResponseWriter, r *http.Request) {
		_ = json.NewEncoder(w).Encode(map[string]any{
			"keys": []map[string]string{{
				"kty": "RSA",
				"use": "sig",
				"kid": "k1",
				"alg": "RS256",
				"n":   base64.RawURLEncoding.EncodeToString(priv.PublicKey.N.Bytes()),
				"e":   base64.RawURLEncoding.EncodeToString(big.NewInt(int64(priv.PublicKey.E)).Bytes()),
			}},
		})
	})
	ji.server = httptest.NewServer(mux)
	t.Cleanup(ji.server.Close)
	return ji
}

func (j *jwtIssuer) sign(t *testing.T, aud, email string, verified bool, exp time.Time) string {
	t.Helper()
	hb, _ := json.Marshal(map[string]string{"alg": "RS256", "typ": "JWT", "kid": "k1"})
	pb, _ := json.Marshal(map[string]any{
		"iss":            j.server.URL,
		"sub":            "sub-" + email,
		"aud":            aud,
		"exp":            exp.Unix(),
		"iat":            time.Now().Add(-10 * time.Second).Unix(),
		"email":          email,
		"email_verified": verified,
	})
	input := base64.RawURLEncoding.EncodeToString(hb) + "." + base64.RawURLEncoding.EncodeToString(pb)
	sum := sha256.Sum256([]byte(input))
	sig, err := rsa.SignPKCS1v15(rand.Reader, j.priv, crypto.SHA256, sum[:])
	if err != nil {
		t.Fatalf("sign: %v", err)
	}
	return input + "." + base64.RawURLEncoding.EncodeToString(sig)
}

type mockFirestore struct {
	server *httptest.Server
	calls  atomic.Int32
	docs   map[string]mockFirestoreDoc
}

type mockFirestoreDoc struct {
	status int
	body   string
}

func newMockFirestore(t *testing.T) *mockFirestore {
	t.Helper()
	mf := &mockFirestore{
		docs: map[string]mockFirestoreDoc{
			"invited@example.com": {
				status: http.StatusOK,
				body:   `{"fields":{"enabled":{"booleanValue":true}}}`,
			},
			"disabled@example.com": {
				status: http.StatusOK,
				body:   `{"fields":{"enabled":{"booleanValue":false}}}`,
			},
			"missing-enabled@example.com": {
				status: http.StatusOK,
				body:   `{"fields":{"displayName":{"stringValue":"No Enabled Field"}}}`,
			},
			"firestore-500@example.com": {
				status: http.StatusInternalServerError,
				body:   `{"error":{"message":"secret-firestore-internal-detail bearer=secret-adc-token"}}`,
			},
		},
	}
	mf.server = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mf.calls.Add(1)
		const prefix = "/v1/projects/gcp-pumpkin-test/databases/(default)/documents/players/"
		if !strings.HasPrefix(r.URL.Path, prefix) {
			w.WriteHeader(http.StatusNotFound)
			return
		}
		email := strings.TrimPrefix(r.URL.Path, prefix)
		doc, ok := mf.docs[email]
		if !ok {
			w.WriteHeader(http.StatusNotFound)
			return
		}
		w.WriteHeader(doc.status)
		_, _ = w.Write([]byte(doc.body))
	}))
	t.Cleanup(mf.server.Close)
	return mf
}

func setupTestServer(t *testing.T, rateLimit int) (*Server, *jwtIssuer, *countingKube, *mockFirestore) {
	t.Helper()
	issuer := newJWTIssuer(t)
	firestore := newMockFirestore(t)
	zero := int32(0)
	kube := &countingKube{
		sts: &k8s.StatefulSet{
			Metadata: k8s.ObjectMeta{Name: "pumpkin", Namespace: "gcp-pumpkin"},
			Spec:     k8s.StatefulSetSpec{Replicas: &zero},
		},
	}

	cfg := config.Config{
		KubeAPIURL:                 "https://gke.internal.example",
		KubeNamespace:              "gcp-pumpkin",
		KubeStatefulSetName:        "pumpkin",
		KubePodSelector:            "app.kubernetes.io/name=pumpkin",
		KubePublicSvcName:          "pumpkin-public",
		MinecraftPort:              25565,
		PlayerOIDCIssuer:           issuer.server.URL,
		PlayerOIDCAudience:         "google-oauth-web-client-id",
		FirestoreProjectID:         "gcp-pumpkin-test",
		FirestoreDatabase:          "(default)",
		FirestorePlayersCollection: "players",
		FirestoreEndpoint:          firestore.server.URL,
		SchedulerOIDCIssuer:        issuer.server.URL,
		SchedulerOIDCAudience:      "https://pumpkin-manager-service.run.app",
		SchedulerSAEmail:           "pumpkin-cleanup@project.iam.gserviceaccount.com",
		AllowedWebOrigin:           "https://storage.googleapis.com",
		StartupTimeout:             10 * time.Minute,
		StartupGracePeriod:         5 * time.Minute,
		StartInFlightGrace:         30 * time.Second,
		OrphanDeletionThreshold:    5 * time.Minute,
		MCProbeTimeout:             2 * time.Second,
		StartRateLimitPerMinute:    rateLimit,
	}

	mgr := manager.New(cfg, kube, okProber{}, manager.Options{})
	playerVer := auth.NewOIDCVerifier(cfg.PlayerOIDCIssuer, cfg.PlayerOIDCAudience, issuer.server.Client())
	playerAuth, err := auth.NewFirestoreAuthorizer(auth.FirestoreAuthorizerOptions{
		Endpoint:   cfg.FirestoreEndpoint,
		ProjectID:  cfg.FirestoreProjectID,
		Database:   cfg.FirestoreDatabase,
		Collection: cfg.FirestorePlayersCollection,
		Token: func(context.Context) (string, error) {
			return "secret-adc-token", nil
		},
		HTTPClient: firestore.server.Client(),
	})
	if err != nil {
		t.Fatalf("NewFirestoreAuthorizer: %v", err)
	}
	schedVer := auth.NewOIDCVerifier(cfg.SchedulerOIDCIssuer, cfg.SchedulerOIDCAudience, issuer.server.Client())
	lim := ratelimit.New(rateLimit, time.Minute, time.Now)

	srv := NewServer(cfg, Dependencies{
		Service:           mgr,
		PlayerVerifier:    playerVer,
		PlayerAuthorizer:  playerAuth,
		SchedulerVerifier: schedVer,
		StartLimiter:      lim,
	})
	return srv, issuer, kube, firestore
}

func TestAuthDecisionsAndNoK8sCallsOnReject(t *testing.T) {
	srv, issuer, kube, firestore := setupTestServer(t, 10)
	exp := time.Now().Add(10 * time.Minute)

	invitedTok := issuer.sign(t, "google-oauth-web-client-id", "invited@example.com", true, exp)
	mixedCaseInvitedTok := issuer.sign(t, "google-oauth-web-client-id", "Invited@Example.COM", true, exp)
	disabledTok := issuer.sign(t, "google-oauth-web-client-id", "disabled@example.com", true, exp)
	missingDocTok := issuer.sign(t, "google-oauth-web-client-id", "revoked@example.com", true, exp)
	missingFieldTok := issuer.sign(t, "google-oauth-web-client-id", "missing-enabled@example.com", true, exp)
	firestore500Tok := issuer.sign(t, "google-oauth-web-client-id", "firestore-500@example.com", true, exp)
	unverifiedTok := issuer.sign(t, "google-oauth-web-client-id", "invited@example.com", false, exp)
	wrongAudTok := issuer.sign(t, "wrong-client-id", "invited@example.com", true, exp)
	expiredTok := issuer.sign(t, "google-oauth-web-client-id", "invited@example.com", true, time.Now().Add(-5*time.Minute))
	schedulerTok := issuer.sign(t, "https://pumpkin-manager-service.run.app", "pumpkin-cleanup@project.iam.gserviceaccount.com", true, exp)
	otherSATok := issuer.sign(t, "https://pumpkin-manager-service.run.app", "other-sa@project.iam.gserviceaccount.com", true, exp)

	// Healthz is unauthenticated.
	rec := httptest.NewRecorder()
	srv.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/healthz", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /healthz = %d, want 200", rec.Code)
	}

	rejectCases := []struct {
		name     string
		method   string
		path     string
		token    string
		wantCode int
	}{
		{"anonymous status", http.MethodGet, "/v1/status", "", http.StatusUnauthorized},
		{"anonymous start", http.MethodPost, "/v1/start", "", http.StatusUnauthorized},
		{"anonymous cleanup", http.MethodPost, "/internal/cleanup", "", http.StatusUnauthorized},
		{"malformed token status", http.MethodGet, "/v1/status", "not-a-jwt", http.StatusUnauthorized},
		{"expired token start", http.MethodPost, "/v1/start", expiredTok, http.StatusUnauthorized},
		{"wrong audience status", http.MethodGet, "/v1/status", wrongAudTok, http.StatusForbidden},
		{"unverified email start", http.MethodPost, "/v1/start", unverifiedTok, http.StatusForbidden},
		{"disabled player status", http.MethodGet, "/v1/status", disabledTok, http.StatusForbidden},
		{"disabled player start", http.MethodPost, "/v1/start", disabledTok, http.StatusForbidden},
		{"missing doc player status", http.MethodGet, "/v1/status", missingDocTok, http.StatusForbidden},
		{"missing doc player start", http.MethodPost, "/v1/start", missingDocTok, http.StatusForbidden},
		{"missing enabled field status", http.MethodGet, "/v1/status", missingFieldTok, http.StatusForbidden},
		{"firestore 500 fail closed status", http.MethodGet, "/v1/status", firestore500Tok, http.StatusServiceUnavailable},
		{"firestore 500 fail closed start", http.MethodPost, "/v1/start", firestore500Tok, http.StatusServiceUnavailable},
		{"player token rejected on cleanup", http.MethodPost, "/internal/cleanup", invitedTok, http.StatusForbidden},
		{"scheduler token rejected on start", http.MethodPost, "/v1/start", schedulerTok, http.StatusForbidden},
		{"scheduler token rejected on status", http.MethodGet, "/v1/status", schedulerTok, http.StatusForbidden},
		{"other SA rejected on cleanup", http.MethodPost, "/internal/cleanup", otherSATok, http.StatusForbidden},
	}

	for _, tc := range rejectCases {
		t.Run(tc.name, func(t *testing.T) {
			before := kube.calls.Load()
			req := httptest.NewRequest(tc.method, tc.path, nil)
			if tc.token != "" {
				req.Header.Set("Authorization", "Bearer "+tc.token)
			}
			w := httptest.NewRecorder()
			srv.ServeHTTP(w, req)

			if w.Code != tc.wantCode {
				t.Fatalf("status = %d, want %d (body: %s)", w.Code, tc.wantCode, w.Body.String())
			}
			if kube.calls.Load() != before {
				t.Fatalf("rejected request triggered Kubernetes API calls!")
			}
			body := w.Body.String()
			for _, secret := range []string{"secret-firestore-internal-detail", "secret-adc-token", firestore.server.URL} {
				if strings.Contains(body, secret) {
					t.Fatalf("error response leaked internal Firestore detail %q: %s", secret, body)
				}
			}
		})
	}

	// Invited player (including mixed-case email normalization) allowed on /v1/status and /v1/start.
	req := httptest.NewRequest(http.MethodGet, "/v1/status", nil)
	req.Header.Set("Authorization", "Bearer "+mixedCaseInvitedTok)
	w := httptest.NewRecorder()
	srv.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("invited GET /v1/status = %d, want 200 (body: %s)", w.Code, w.Body.String())
	}

	reqStart := httptest.NewRequest(http.MethodPost, "/v1/start", nil)
	reqStart.Header.Set("Authorization", "Bearer "+invitedTok)
	wStart := httptest.NewRecorder()
	srv.ServeHTTP(wStart, reqStart)
	if wStart.Code != http.StatusAccepted {
		t.Fatalf("invited POST /v1/start = %d, want 202 (body: %s)", wStart.Code, wStart.Body.String())
	}

	// Scheduler token allowed on /internal/cleanup and must NEVER query Firestore.
	fsBefore := firestore.calls.Load()
	reqClean := httptest.NewRequest(http.MethodPost, "/internal/cleanup", nil)
	reqClean.Header.Set("Authorization", "Bearer "+schedulerTok)
	wClean := httptest.NewRecorder()
	srv.ServeHTTP(wClean, reqClean)
	if wClean.Code != http.StatusOK {
		t.Fatalf("scheduler POST /internal/cleanup = %d, want 200 (body: %s)", wClean.Code, wClean.Body.String())
	}
	if firestore.calls.Load() != fsBefore {
		t.Fatalf("cleanup endpoint unexpectedly queried Firestore")
	}
}

func TestFirestoreUnreachableFailsClosed(t *testing.T) {
	srv, issuer, kube, firestore := setupTestServer(t, 10)
	// Shut down mock Firestore to simulate unreachable backend.
	firestore.server.Close()

	tok := issuer.sign(t, "google-oauth-web-client-id", "invited@example.com", true, time.Now().Add(10*time.Minute))
	before := kube.calls.Load()

	req := httptest.NewRequest(http.MethodPost, "/v1/start", nil)
	req.Header.Set("Authorization", "Bearer "+tok)
	w := httptest.NewRecorder()
	srv.ServeHTTP(w, req)

	if w.Code != http.StatusServiceUnavailable {
		t.Fatalf("status = %d, want 503 (body: %s)", w.Code, w.Body.String())
	}
	if kube.calls.Load() != before {
		t.Fatalf("unreachable Firestore triggered Kubernetes API calls!")
	}
	body := w.Body.String()
	for _, secret := range []string{firestore.server.URL, "127.0.0.1", "secret-adc-token"} {
		if strings.Contains(body, secret) {
			t.Fatalf("response leaked internal detail %q: %s", secret, body)
		}
	}
}

func TestStartRateLimiting(t *testing.T) {
	srv, issuer, _, _ := setupTestServer(t, 2)
	tok := issuer.sign(t, "google-oauth-web-client-id", "invited@example.com", true, time.Now().Add(10*time.Minute))

	for i := 0; i < 2; i++ {
		req := httptest.NewRequest(http.MethodPost, "/v1/start", nil)
		req.Header.Set("Authorization", "Bearer "+tok)
		w := httptest.NewRecorder()
		srv.ServeHTTP(w, req)
		if w.Code != http.StatusAccepted {
			t.Fatalf("request %d status = %d, want 202", i+1, w.Code)
		}
	}

	req := httptest.NewRequest(http.MethodPost, "/v1/start", nil)
	req.Header.Set("Authorization", "Bearer "+tok)
	w := httptest.NewRecorder()
	srv.ServeHTTP(w, req)
	if w.Code != http.StatusTooManyRequests {
		t.Fatalf("3rd request status = %d, want 429", w.Code)
	}
}

func TestCORSAndAuthIndependence(t *testing.T) {
	srv, issuer, _, _ := setupTestServer(t, 10)
	tok := issuer.sign(t, "google-oauth-web-client-id", "invited@example.com", true, time.Now().Add(10*time.Minute))

	// Allowed origin preflight OPTIONS.
	req := httptest.NewRequest(http.MethodOptions, "/v1/start", nil)
	req.Header.Set("Origin", "https://storage.googleapis.com")
	w := httptest.NewRecorder()
	srv.ServeHTTP(w, req)
	if w.Code != http.StatusNoContent {
		t.Fatalf("OPTIONS status = %d, want 204", w.Code)
	}
	if got := w.Header().Get("Access-Control-Allow-Origin"); got != "https://storage.googleapis.com" {
		t.Fatalf("ACAO = %q, want https://storage.googleapis.com", got)
	}
	if !strings.Contains(w.Header().Get("Access-Control-Allow-Headers"), "Authorization") {
		t.Fatalf("missing Authorization in ACAH: %q", w.Header().Get("Access-Control-Allow-Headers"))
	}

	// Disallowed origin gets NO ACAO header.
	reqBad := httptest.NewRequest(http.MethodOptions, "/v1/start", nil)
	reqBad.Header.Set("Origin", "https://evil.example.com")
	wBad := httptest.NewRecorder()
	srv.ServeHTTP(wBad, reqBad)
	if got := wBad.Header().Get("Access-Control-Allow-Origin"); got != "" {
		t.Fatalf("disallowed origin received ACAO %q", got)
	}

	// Auth still enforced even with matching Origin header.
	reqNoAuth := httptest.NewRequest(http.MethodPost, "/v1/start", nil)
	reqNoAuth.Header.Set("Origin", "https://storage.googleapis.com")
	wNoAuth := httptest.NewRecorder()
	srv.ServeHTTP(wNoAuth, reqNoAuth)
	if wNoAuth.Code != http.StatusUnauthorized {
		t.Fatalf("unauthenticated request with valid Origin = %d, want 401", wNoAuth.Code)
	}

	// Auth still enforced without Origin header (non-browser caller).
	reqNoOrigin := httptest.NewRequest(http.MethodGet, "/v1/status", nil)
	wNoOrigin := httptest.NewRecorder()
	srv.ServeHTTP(wNoOrigin, reqNoOrigin)
	if wNoOrigin.Code != http.StatusUnauthorized {
		t.Fatalf("unauthenticated request without Origin = %d, want 401", wNoOrigin.Code)
	}

	// Authenticated request with valid Origin gets both 200 and ACAO + no-store.
	reqOK := httptest.NewRequest(http.MethodGet, "/v1/status", nil)
	reqOK.Header.Set("Origin", "https://storage.googleapis.com")
	reqOK.Header.Set("Authorization", "Bearer "+tok)
	wOK := httptest.NewRecorder()
	srv.ServeHTTP(wOK, reqOK)
	if wOK.Code != http.StatusOK || wOK.Header().Get("Access-Control-Allow-Origin") != "https://storage.googleapis.com" ||
		wOK.Header().Get("Cache-Control") != "no-store" {
		t.Fatalf("unexpected response: code=%d headers=%v", wOK.Code, wOK.Header())
	}
}

func TestSafeErrorResponsesNeverLeakInternalDetails(t *testing.T) {
	srv, issuer, kube, _ := setupTestServer(t, 10)
	kube.err = errors.New("dial tcp 10.99.88.77:443 bearer=super-secret-token https://gke.internal.example/apis")
	tok := issuer.sign(t, "google-oauth-web-client-id", "invited@example.com", true, time.Now().Add(10*time.Minute))

	req := httptest.NewRequest(http.MethodGet, "/v1/status", nil)
	req.Header.Set("Authorization", "Bearer "+tok)
	w := httptest.NewRecorder()
	srv.ServeHTTP(w, req)

	if w.Code != http.StatusServiceUnavailable {
		t.Fatalf("status = %d, want 503", w.Code)
	}
	body := w.Body.String()
	for _, secret := range []string{"10.99.88.77", "super-secret-token", "gke.internal.example"} {
		if strings.Contains(body, secret) {
			t.Fatalf("response leaked internal detail %q: %s", secret, body)
		}
	}
}
