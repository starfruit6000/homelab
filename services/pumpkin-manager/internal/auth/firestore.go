package auth

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"
)

const (
	defaultFirestoreEndpoint   = "https://firestore.googleapis.com"
	defaultFirestoreDatabase   = "(default)"
	defaultFirestoreCollection = "players"
	defaultFirestoreTimeout    = 5 * time.Second
	maxFirestoreBodyBytes      = 256 * 1024 // 256 KiB
)

// PlayerAuthorizer determines whether an authenticated player email is permitted to access player endpoints.
type PlayerAuthorizer interface {
	IsAllowed(ctx context.Context, email string) (bool, error)
}

// TokenFunc returns a bearer OAuth2 access token for authenticating to Google Cloud APIs.
type TokenFunc func(ctx context.Context) (string, error)

// FirestoreAuthorizerOptions configures a FirestoreAuthorizer.
type FirestoreAuthorizerOptions struct {
	Endpoint   string
	ProjectID  string
	Database   string
	Collection string
	Token      TokenFunc
	HTTPClient *http.Client
	Timeout    time.Duration
}

// FirestoreAuthorizer performs live fail-closed per-player authorization checks against
// Google Cloud Firestore documents at {collection}/{lowercaseEmail}.
type FirestoreAuthorizer struct {
	endpoint   string
	projectID  string
	database   string
	collection string
	tokenFn    TokenFunc
	httpClient *http.Client
	timeout    time.Duration
}

// NewFirestoreAuthorizer constructs a FirestoreAuthorizer.
func NewFirestoreAuthorizer(opts FirestoreAuthorizerOptions) (*FirestoreAuthorizer, error) {
	if strings.TrimSpace(opts.ProjectID) == "" {
		return nil, errors.New("firestore project id is required")
	}
	if opts.Token == nil {
		return nil, errors.New("firestore token provider is required")
	}
	endpoint := strings.TrimRight(strings.TrimSpace(opts.Endpoint), "/")
	if endpoint == "" {
		endpoint = defaultFirestoreEndpoint
	}
	database := strings.TrimSpace(opts.Database)
	if database == "" {
		database = defaultFirestoreDatabase
	}
	collection := strings.TrimSpace(opts.Collection)
	if collection == "" {
		collection = defaultFirestoreCollection
	}
	timeout := opts.Timeout
	if timeout <= 0 {
		timeout = defaultFirestoreTimeout
	}
	httpClient := opts.HTTPClient
	if httpClient == nil {
		httpClient = &http.Client{Timeout: timeout}
	}

	return &FirestoreAuthorizer{
		endpoint:   endpoint,
		projectID:  strings.TrimSpace(opts.ProjectID),
		database:   database,
		collection: collection,
		tokenFn:    opts.Token,
		httpClient: httpClient,
		timeout:    timeout,
	}, nil
}

type firestoreDocument struct {
	Fields map[string]firestoreValue `json:"fields"`
}

type firestoreValue struct {
	BooleanValue *bool `json:"booleanValue"`
}

// IsAllowed queries Firestore for {collection}/{lowercaseEmail} and returns true only if the
// document exists and fields.enabled.booleanValue == true. Missing documents and enabled != true
// return (false, nil). Any transient, network, auth, or decode error returns a non-nil error so
// callers fail closed with 503 Service Unavailable.
func (a *FirestoreAuthorizer) IsAllowed(ctx context.Context, email string) (bool, error) {
	normalized := strings.ToLower(strings.TrimSpace(email))
	if normalized == "" {
		return false, nil
	}

	reqCtx, cancel := context.WithTimeout(ctx, a.timeout)
	defer cancel()

	token, err := a.tokenFn(reqCtx)
	if err != nil {
		return false, fmt.Errorf("acquire firestore access token: %w", err)
	}
	if strings.TrimSpace(token) == "" {
		return false, errors.New("empty firestore access token")
	}

	dbSegment := a.database
	if dbSegment != defaultFirestoreDatabase {
		dbSegment = url.PathEscape(dbSegment)
	}

	docURL := fmt.Sprintf("%s/v1/projects/%s/databases/%s/documents/%s/%s",
		a.endpoint,
		url.PathEscape(a.projectID),
		dbSegment,
		url.PathEscape(a.collection),
		url.PathEscape(normalized),
	)

	req, err := http.NewRequestWithContext(reqCtx, http.MethodGet, docURL, nil)
	if err != nil {
		return false, fmt.Errorf("build firestore request: %w", err)
	}
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Accept", "application/json")

	resp, err := a.httpClient.Do(req)
	if err != nil {
		return false, fmt.Errorf("query firestore: %w", err)
	}
	defer resp.Body.Close()

	switch resp.StatusCode {
	case http.StatusNotFound:
		return false, nil
	case http.StatusOK:
		body, err := io.ReadAll(io.LimitReader(resp.Body, maxFirestoreBodyBytes))
		if err != nil {
			return false, fmt.Errorf("read firestore response: %w", err)
		}
		var doc firestoreDocument
		if err := json.Unmarshal(body, &doc); err != nil {
			return false, fmt.Errorf("decode firestore document: %w", err)
		}
		field, ok := doc.Fields["enabled"]
		if !ok || field.BooleanValue == nil || !*field.BooleanValue {
			return false, nil
		}
		return true, nil
	default:
		return false, fmt.Errorf("firestore lookup returned status %d", resp.StatusCode)
	}
}
