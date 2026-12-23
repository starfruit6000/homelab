package k8s

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"
)

const defaultMetadataTokenURL = "http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token?scopes=https://www.googleapis.com/auth/cloud-platform"

// TokenProvider returns a bearer token for authenticating against the Kubernetes API.
type TokenProvider interface {
	Token(ctx context.Context) (string, error)
}

// StaticTokenProvider always returns a fixed bearer token.
type StaticTokenProvider struct {
	BearerToken string
}

// Token returns the configured static token.
func (s StaticTokenProvider) Token(context.Context) (string, error) {
	if s.BearerToken == "" {
		return "", errors.New("empty bearer token")
	}
	return s.BearerToken, nil
}

// FileTokenProvider reads a bearer token from disk on each call.
type FileTokenProvider struct {
	Path string
}

// Token reads and trims the bearer token file.
func (f FileTokenProvider) Token(context.Context) (string, error) {
	raw, err := os.ReadFile(f.Path)
	if err != nil {
		return "", fmt.Errorf("read bearer token file: %w", err)
	}
	tok := strings.TrimSpace(string(raw))
	if tok == "" {
		return "", errors.New("bearer token file is empty")
	}
	return tok, nil
}

// MetadataTokenProvider fetches and caches OAuth2 access tokens from the GCE/Cloud Run metadata server.
type MetadataTokenProvider struct {
	URL        string
	HTTPClient *http.Client
	Now        func() time.Time

	mu     sync.Mutex
	token  string
	expiry time.Time
}

// NewMetadataTokenProvider constructs a MetadataTokenProvider targeting the GCP metadata server.
func NewMetadataTokenProvider() *MetadataTokenProvider {
	return &MetadataTokenProvider{
		URL:        defaultMetadataTokenURL,
		HTTPClient: &http.Client{Timeout: 5 * time.Second},
		Now:        time.Now,
	}
}

type metadataTokenResponse struct {
	AccessToken string `json:"access_token"`
	ExpiresIn   int64  `json:"expires_in"`
	TokenType   string `json:"token_type"`
}

// Token returns a cached access token or refreshes it from the metadata server.
func (m *MetadataTokenProvider) Token(ctx context.Context) (string, error) {
	m.mu.Lock()
	defer m.mu.Unlock()

	nowFn := m.Now
	if nowFn == nil {
		nowFn = time.Now
	}
	now := nowFn()
	if m.token != "" && now.Add(60*time.Second).Before(m.expiry) {
		return m.token, nil
	}

	targetURL := m.URL
	if targetURL == "" {
		targetURL = defaultMetadataTokenURL
	}
	client := m.HTTPClient
	if client == nil {
		client = &http.Client{Timeout: 5 * time.Second}
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, targetURL, nil)
	if err != nil {
		return "", fmt.Errorf("build metadata token request: %w", err)
	}
	req.Header.Set("Metadata-Flavor", "Google")

	resp, err := client.Do(req)
	if err != nil {
		return "", fmt.Errorf("request metadata token: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("metadata server returned status %d", resp.StatusCode)
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 64*1024))
	if err != nil {
		return "", fmt.Errorf("read metadata token response: %w", err)
	}
	var parsed metadataTokenResponse
	if err := json.Unmarshal(body, &parsed); err != nil {
		return "", fmt.Errorf("decode metadata token response: %w", err)
	}
	if parsed.AccessToken == "" {
		return "", errors.New("metadata server returned empty access token")
	}

	ttl := time.Duration(parsed.ExpiresIn) * time.Second
	if ttl <= 0 {
		ttl = 5 * time.Minute
	}
	m.token = parsed.AccessToken
	m.expiry = now.Add(ttl)
	return m.token, nil
}
