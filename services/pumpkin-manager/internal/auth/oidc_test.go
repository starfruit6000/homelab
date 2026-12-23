package auth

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
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

type testOIDCProvider struct {
	server    *httptest.Server
	mu        sync.RWMutex
	keys      map[string]*rsa.PrivateKey
	jwksCalls atomic.Int32
}

func newTestOIDCProvider(t *testing.T) *testOIDCProvider {
	t.Helper()
	p := &testOIDCProvider{
		keys: make(map[string]*rsa.PrivateKey),
	}
	p.addKey(t, "key-1")

	mux := http.NewServeMux()
	mux.HandleFunc("/.well-known/openid-configuration", func(w http.ResponseWriter, r *http.Request) {
		_ = json.NewEncoder(w).Encode(map[string]string{
			"issuer":   p.server.URL,
			"jwks_uri": p.server.URL + "/jwks",
		})
	})
	mux.HandleFunc("/jwks", func(w http.ResponseWriter, r *http.Request) {
		p.jwksCalls.Add(1)
		p.mu.RLock()
		defer p.mu.RUnlock()
		var out []jwkKey
		for kid, priv := range p.keys {
			out = append(out, jwkKey{
				Kty: "RSA",
				Use: "sig",
				Kid: kid,
				Alg: "RS256",
				N:   base64.RawURLEncoding.EncodeToString(priv.PublicKey.N.Bytes()),
				E:   base64.RawURLEncoding.EncodeToString(big.NewInt(int64(priv.PublicKey.E)).Bytes()),
			})
		}
		_ = json.NewEncoder(w).Encode(jwksDoc{Keys: out})
	})

	p.server = httptest.NewServer(mux)
	t.Cleanup(p.server.Close)
	return p
}

func (p *testOIDCProvider) addKey(t *testing.T, kid string) *rsa.PrivateKey {
	t.Helper()
	priv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate rsa key: %v", err)
	}
	p.mu.Lock()
	p.keys[kid] = priv
	p.mu.Unlock()
	return priv
}

func (p *testOIDCProvider) sign(t *testing.T, kid string, claims map[string]any) string {
	t.Helper()
	p.mu.RLock()
	priv := p.keys[kid]
	p.mu.RUnlock()
	return signJWTWithKey(t, priv, map[string]string{"alg": "RS256", "typ": "JWT", "kid": kid}, claims)
}

func signJWTWithKey(t *testing.T, priv *rsa.PrivateKey, header map[string]string, claims map[string]any) string {
	t.Helper()
	hb, err := json.Marshal(header)
	if err != nil {
		t.Fatalf("marshal header: %v", err)
	}
	pb, err := json.Marshal(claims)
	if err != nil {
		t.Fatalf("marshal claims: %v", err)
	}
	hEnc := base64.RawURLEncoding.EncodeToString(hb)
	pEnc := base64.RawURLEncoding.EncodeToString(pb)
	input := hEnc + "." + pEnc
	sum := sha256.Sum256([]byte(input))
	sig, err := rsa.SignPKCS1v15(rand.Reader, priv, crypto.SHA256, sum[:])
	if err != nil {
		t.Fatalf("sign jwt: %v", err)
	}
	return input + "." + base64.RawURLEncoding.EncodeToString(sig)
}

func TestOIDCVerifierValidAndKeyRotation(t *testing.T) {
	prov := newTestOIDCProvider(t)
	now := time.Date(2026, 12, 23, 18, 0, 0, 0, time.UTC)

	v := NewOIDCVerifier(prov.server.URL, "expected-aud", prov.server.Client())
	v.now = func() time.Time { return now }

	tok := prov.sign(t, "key-1", map[string]any{
		"iss":            prov.server.URL,
		"sub":            "user-123",
		"aud":            "expected-aud",
		"exp":            now.Add(10 * time.Minute).Unix(),
		"iat":            now.Unix(),
		"email":          "Player@Example.COM",
		"email_verified": true,
	})

	claims, err := v.Verify(context.Background(), tok)
	if err != nil {
		t.Fatalf("Verify returned error: %v", err)
	}
	if claims.Email != "player@example.com" || !claims.EmailVerified || claims.Subject != "user-123" {
		t.Fatalf("unexpected claims: %+v", claims)
	}

	// Second verification should hit JWKS cache.
	if _, err := v.Verify(context.Background(), tok); err != nil {
		t.Fatalf("second Verify failed: %v", err)
	}
	if got := prov.jwksCalls.Load(); got != 1 {
		t.Fatalf("jwks calls = %d, want 1 (cached)", got)
	}

	// Rotate to key-2 and advance past minimum refresh delay.
	prov.addKey(t, "key-2")
	now = now.Add(30 * time.Second)
	tok2 := prov.sign(t, "key-2", map[string]any{
		"iss":            prov.server.URL,
		"sub":            "user-456",
		"aud":            []string{"other", "expected-aud"},
		"exp":            now.Add(10 * time.Minute).Unix(),
		"email":          "player2@example.com",
		"email_verified": true,
	})
	claims2, err := v.Verify(context.Background(), tok2)
	if err != nil {
		t.Fatalf("Verify after rotation failed: %v", err)
	}
	if claims2.Email != "player2@example.com" {
		t.Fatalf("unexpected rotated claims: %+v", claims2)
	}
	if got := prov.jwksCalls.Load(); got != 2 {
		t.Fatalf("jwks calls = %d, want 2 after rotation", got)
	}
}

func TestOIDCVerifierRejections(t *testing.T) {
	prov := newTestOIDCProvider(t)
	otherKey, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate other key: %v", err)
	}
	now := time.Date(2026, 12, 23, 18, 0, 0, 0, time.UTC)

	v := NewOIDCVerifier(prov.server.URL, "expected-aud", prov.server.Client())
	v.now = func() time.Time { return now }

	tests := []struct {
		name    string
		token   string
		wantErr error
	}{
		{
			name:    "malformed",
			token:   "not.a.valid.jwt",
			wantErr: ErrInvalidToken,
		},
		{
			name:    "alg none rejected",
			token:   base64.RawURLEncoding.EncodeToString([]byte(`{"alg":"none","kid":"key-1"}`)) + "." + base64.RawURLEncoding.EncodeToString([]byte(`{}`)) + ".",
			wantErr: ErrInvalidToken,
		},
		{
			name: "wrong signature key",
			token: signJWTWithKey(t, otherKey, map[string]string{"alg": "RS256", "kid": "key-1"}, map[string]any{
				"iss":            prov.server.URL,
				"aud":            "expected-aud",
				"exp":            now.Add(5 * time.Minute).Unix(),
				"email":          "a@example.com",
				"email_verified": true,
			}),
			wantErr: ErrInvalidToken,
		},
		{
			name: "expired token",
			token: prov.sign(t, "key-1", map[string]any{
				"iss":            prov.server.URL,
				"aud":            "expected-aud",
				"exp":            now.Add(-2 * time.Minute).Unix(),
				"email":          "a@example.com",
				"email_verified": true,
			}),
			wantErr: ErrInvalidToken,
		},
		{
			name: "not before in future",
			token: prov.sign(t, "key-1", map[string]any{
				"iss":            prov.server.URL,
				"aud":            "expected-aud",
				"exp":            now.Add(10 * time.Minute).Unix(),
				"nbf":            now.Add(5 * time.Minute).Unix(),
				"email":          "a@example.com",
				"email_verified": true,
			}),
			wantErr: ErrInvalidToken,
		},
		{
			name: "wrong issuer",
			token: prov.sign(t, "key-1", map[string]any{
				"iss":            "https://evil.example.com",
				"aud":            "expected-aud",
				"exp":            now.Add(5 * time.Minute).Unix(),
				"email":          "a@example.com",
				"email_verified": true,
			}),
			wantErr: ErrInvalidToken,
		},
		{
			name: "wrong audience",
			token: prov.sign(t, "key-1", map[string]any{
				"iss":            prov.server.URL,
				"aud":            "different-aud",
				"exp":            now.Add(5 * time.Minute).Unix(),
				"email":          "a@example.com",
				"email_verified": true,
			}),
			wantErr: ErrAudienceMismatch,
		},
		{
			name: "unverified email",
			token: prov.sign(t, "key-1", map[string]any{
				"iss":            prov.server.URL,
				"aud":            "expected-aud",
				"exp":            now.Add(5 * time.Minute).Unix(),
				"email":          "a@example.com",
				"email_verified": false,
			}),
			wantErr: ErrEmailNotVerified,
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			_, err := v.Verify(context.Background(), tc.token)
			if !errors.Is(err, tc.wantErr) {
				t.Fatalf("Verify error = %v, want %v", err, tc.wantErr)
			}
		})
	}
}
