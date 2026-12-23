package auth

import (
	"context"
	"crypto"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math/big"
	"net/http"
	"strings"
	"sync"
	"time"
)

var (
	// ErrInvalidToken indicates a missing, malformed, expired, wrong-issuer, or invalidly signed JWT.
	ErrInvalidToken = errors.New("invalid token")
	// ErrAudienceMismatch indicates a valid JWT whose audience does not match the expected audience.
	ErrAudienceMismatch = errors.New("token audience mismatch")
	// ErrEmailNotVerified indicates a valid JWT without a verified email address.
	ErrEmailNotVerified = errors.New("email not verified")
)

const (
	defaultCacheTTL        = 1 * time.Hour
	defaultMinRefreshDelay = 10 * time.Second
	defaultClockSkew       = 30 * time.Second
	maxDiscoveryBodyBytes  = 1 << 20 // 1 MiB
)

// Claims contains the verified OIDC identity fields used for authorization.
type Claims struct {
	Subject       string
	Email         string
	EmailVerified bool
	Issuer        string
	Audiences     []string
	ExpiresAt     time.Time
}

// Verifier verifies a raw OIDC JWT and returns validated identity claims.
type Verifier interface {
	Verify(ctx context.Context, rawToken string) (Claims, error)
}

// OIDCVerifier verifies RS256 OIDC ID tokens using OpenID discovery and JWKS.
type OIDCVerifier struct {
	issuer     string
	audience   string
	httpClient *http.Client
	now        func() time.Time
	cacheTTL   time.Duration
	clockSkew  time.Duration

	mu          sync.RWMutex
	jwksURI     string
	keys        map[string]*rsa.PublicKey
	fetchedAt   time.Time
	lastRefresh time.Time
}

// NewOIDCVerifier constructs an OIDCVerifier for the given issuer and audience.
func NewOIDCVerifier(issuer, audience string, httpClient *http.Client) *OIDCVerifier {
	if httpClient == nil {
		httpClient = &http.Client{Timeout: 5 * time.Second}
	}
	return &OIDCVerifier{
		issuer:     strings.TrimRight(issuer, "/"),
		audience:   audience,
		httpClient: httpClient,
		now:        time.Now,
		cacheTTL:   defaultCacheTTL,
		clockSkew:  defaultClockSkew,
		keys:       make(map[string]*rsa.PublicKey),
	}
}

type jwtHeader struct {
	Alg string `json:"alg"`
	Kid string `json:"kid"`
	Typ string `json:"typ"`
}

type audienceList []string

func (a *audienceList) UnmarshalJSON(data []byte) error {
	var single string
	if err := json.Unmarshal(data, &single); err == nil {
		*a = []string{single}
		return nil
	}
	var multi []string
	if err := json.Unmarshal(data, &multi); err == nil {
		*a = multi
		return nil
	}
	return errors.New("invalid aud claim")
}

type jwtPayload struct {
	Issuer        string       `json:"iss"`
	Subject       string       `json:"sub"`
	Audience      audienceList `json:"aud"`
	ExpiresAt     *int64       `json:"exp"`
	NotBefore     *int64       `json:"nbf"`
	IssuedAt      *int64       `json:"iat"`
	Email         string       `json:"email"`
	EmailVerified bool         `json:"email_verified"`
}

// Verify parses, verifies signature via JWKS, and validates claims of a raw JWT string.
func (v *OIDCVerifier) Verify(ctx context.Context, rawToken string) (Claims, error) {
	parts := strings.Split(rawToken, ".")
	if len(parts) != 3 {
		return Claims{}, fmt.Errorf("%w: malformed jwt", ErrInvalidToken)
	}

	headerBytes, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return Claims{}, fmt.Errorf("%w: decode header", ErrInvalidToken)
	}
	var hdr jwtHeader
	if err := json.Unmarshal(headerBytes, &hdr); err != nil {
		return Claims{}, fmt.Errorf("%w: parse header", ErrInvalidToken)
	}
	if hdr.Alg != "RS256" {
		return Claims{}, fmt.Errorf("%w: unsupported alg %q", ErrInvalidToken, hdr.Alg)
	}
	if hdr.Kid == "" {
		return Claims{}, fmt.Errorf("%w: missing kid", ErrInvalidToken)
	}

	payloadBytes, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return Claims{}, fmt.Errorf("%w: decode payload", ErrInvalidToken)
	}
	sigBytes, err := base64.RawURLEncoding.DecodeString(parts[2])
	if err != nil {
		return Claims{}, fmt.Errorf("%w: decode signature", ErrInvalidToken)
	}

	pubKey, err := v.getKey(ctx, hdr.Kid)
	if err != nil {
		return Claims{}, fmt.Errorf("%w: %v", ErrInvalidToken, err)
	}

	signingInput := parts[0] + "." + parts[1]
	digest := sha256.Sum256([]byte(signingInput))
	if err := rsa.VerifyPKCS1v15(pubKey, crypto.SHA256, digest[:], sigBytes); err != nil {
		return Claims{}, fmt.Errorf("%w: invalid signature", ErrInvalidToken)
	}

	var payload jwtPayload
	if err := json.Unmarshal(payloadBytes, &payload); err != nil {
		return Claims{}, fmt.Errorf("%w: parse payload", ErrInvalidToken)
	}

	// Verify issuer and temporal claims before audience/email checks so
	// unauthenticated or expired tokens fail with ErrInvalidToken (401).
	if strings.TrimRight(payload.Issuer, "/") != v.issuer {
		return Claims{}, fmt.Errorf("%w: issuer mismatch", ErrInvalidToken)
	}
	if payload.ExpiresAt == nil {
		return Claims{}, fmt.Errorf("%w: missing exp", ErrInvalidToken)
	}

	now := v.now()
	exp := time.Unix(*payload.ExpiresAt, 0)
	if !now.Before(exp.Add(v.clockSkew)) {
		return Claims{}, fmt.Errorf("%w: token expired", ErrInvalidToken)
	}
	if payload.NotBefore != nil {
		nbf := time.Unix(*payload.NotBefore, 0)
		if now.Add(v.clockSkew).Before(nbf) {
			return Claims{}, fmt.Errorf("%w: token not yet valid", ErrInvalidToken)
		}
	}
	if payload.IssuedAt != nil {
		iat := time.Unix(*payload.IssuedAt, 0)
		if iat.After(now.Add(v.clockSkew)) {
			return Claims{}, fmt.Errorf("%w: token issued in future", ErrInvalidToken)
		}
	}

	if !containsAudience(payload.Audience, v.audience) {
		return Claims{}, ErrAudienceMismatch
	}

	email := strings.ToLower(strings.TrimSpace(payload.Email))
	if email == "" || !payload.EmailVerified {
		return Claims{}, ErrEmailNotVerified
	}

	return Claims{
		Subject:       payload.Subject,
		Email:         email,
		EmailVerified: payload.EmailVerified,
		Issuer:        payload.Issuer,
		Audiences:     []string(payload.Audience),
		ExpiresAt:     exp,
	}, nil
}

func containsAudience(auds []string, expected string) bool {
	for _, a := range auds {
		if a == expected {
			return true
		}
	}
	return false
}

func (v *OIDCVerifier) getKey(ctx context.Context, kid string) (*rsa.PublicKey, error) {
	now := v.now()

	v.mu.RLock()
	if now.Sub(v.fetchedAt) < v.cacheTTL {
		if key, ok := v.keys[kid]; ok {
			v.mu.RUnlock()
			return key, nil
		}
	}
	v.mu.RUnlock()

	if err := v.refreshKeys(ctx); err != nil {
		return nil, err
	}

	v.mu.RLock()
	key, ok := v.keys[kid]
	v.mu.RUnlock()
	if !ok {
		return nil, fmt.Errorf("unknown signing key %q", kid)
	}
	return key, nil
}

type discoveryDoc struct {
	JWKSURI string `json:"jwks_uri"`
}

type jwksDoc struct {
	Keys []jwkKey `json:"keys"`
}

type jwkKey struct {
	Kty string `json:"kty"`
	Use string `json:"use"`
	Kid string `json:"kid"`
	Alg string `json:"alg"`
	N   string `json:"n"`
	E   string `json:"e"`
}

func (v *OIDCVerifier) refreshKeys(ctx context.Context) error {
	v.mu.Lock()
	defer v.mu.Unlock()

	now := v.now()
	if !v.lastRefresh.IsZero() && now.Sub(v.lastRefresh) < defaultMinRefreshDelay && now.Sub(v.fetchedAt) < v.cacheTTL {
		return nil
	}

	jwksURI := v.jwksURI
	if jwksURI == "" || now.Sub(v.fetchedAt) >= v.cacheTTL {
		discURL := v.issuer + "/.well-known/openid-configuration"
		var doc discoveryDoc
		if err := v.fetchJSON(ctx, discURL, &doc); err != nil {
			return fmt.Errorf("fetch oidc discovery: %w", err)
		}
		if doc.JWKSURI == "" {
			return errors.New("oidc discovery missing jwks_uri")
		}
		jwksURI = doc.JWKSURI
	}

	var jwks jwksDoc
	if err := v.fetchJSON(ctx, jwksURI, &jwks); err != nil {
		return fmt.Errorf("fetch jwks: %w", err)
	}

	parsed := make(map[string]*rsa.PublicKey, len(jwks.Keys))
	for _, k := range jwks.Keys {
		if k.Kty != "RSA" || k.Kid == "" {
			continue
		}
		if k.Use != "" && k.Use != "sig" {
			continue
		}
		pub, err := parseRSAPublicKey(k.N, k.E)
		if err != nil {
			continue
		}
		parsed[k.Kid] = pub
	}
	if len(parsed) == 0 {
		return errors.New("jwks contained no usable rsa signing keys")
	}

	v.jwksURI = jwksURI
	v.keys = parsed
	v.fetchedAt = now
	v.lastRefresh = now
	return nil
}

func (v *OIDCVerifier) fetchJSON(ctx context.Context, rawURL string, dst any) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, rawURL, nil)
	if err != nil {
		return err
	}
	resp, err := v.httpClient.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("unexpected status %d from %s", resp.StatusCode, rawURL)
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, maxDiscoveryBodyBytes))
	if err != nil {
		return err
	}
	return json.Unmarshal(body, dst)
}

func parseRSAPublicKey(nB64, eB64 string) (*rsa.PublicKey, error) {
	nBytes, err := base64.RawURLEncoding.DecodeString(nB64)
	if err != nil || len(nBytes) == 0 {
		return nil, errors.New("invalid jwk modulus")
	}
	eBytes, err := base64.RawURLEncoding.DecodeString(eB64)
	if err != nil || len(eBytes) == 0 || len(eBytes) > 4 {
		return nil, errors.New("invalid jwk exponent")
	}
	var e int
	for _, b := range eBytes {
		e = (e << 8) | int(b)
	}
	if e < 3 {
		return nil, errors.New("invalid jwk exponent value")
	}
	return &rsa.PublicKey{
		N: new(big.Int).SetBytes(nBytes),
		E: e,
	}, nil
}
