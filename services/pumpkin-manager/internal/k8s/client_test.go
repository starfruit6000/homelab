package k8s

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"
)

func TestRESTClientOperations(t *testing.T) {
	mux := http.NewServeMux()

	mux.HandleFunc("GET /apis/apps/v1/namespaces/gcp-pumpkin/statefulsets/pumpkin", func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer test-token" {
			t.Errorf("missing bearer auth header")
		}
		reps := int32(1)
		_ = json.NewEncoder(w).Encode(StatefulSet{
			Metadata: ObjectMeta{Name: "pumpkin", Namespace: "gcp-pumpkin"},
			Spec:     StatefulSetSpec{Replicas: &reps},
			Status:   StatefulSetStatus{Replicas: 1, ReadyReplicas: 1, ObservedGeneration: 3},
		})
	})

	mux.HandleFunc("PATCH /apis/apps/v1/namespaces/gcp-pumpkin/statefulsets/pumpkin/scale", func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Content-Type") != "application/merge-patch+json" {
			t.Errorf("Content-Type = %q, want application/merge-patch+json", r.Header.Get("Content-Type"))
		}
		var body struct {
			Spec struct {
				Replicas int32 `json:"replicas"`
			} `json:"spec"`
		}
		if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
			t.Fatalf("decode scale patch: %v", err)
		}
		if body.Spec.Replicas != 1 {
			t.Errorf("replicas = %d, want 1", body.Spec.Replicas)
		}
		w.WriteHeader(http.StatusOK)
	})

	mux.HandleFunc("GET /api/v1/namespaces/gcp-pumpkin/pods", func(w http.ResponseWriter, r *http.Request) {
		if got := r.URL.Query().Get("labelSelector"); got != "app.kubernetes.io/name=pumpkin" {
			t.Errorf("labelSelector = %q, want app.kubernetes.io/name=pumpkin", got)
		}
		_ = json.NewEncoder(w).Encode(PodList{
			Items: []Pod{{Metadata: ObjectMeta{Name: "pumpkin-0"}, Status: PodStatus{Phase: "Running"}}},
		})
	})

	mux.HandleFunc("GET /api/v1/namespaces/gcp-pumpkin/services/pumpkin-public", func(w http.ResponseWriter, r *http.Request) {
		_ = json.NewEncoder(w).Encode(Service{
			Metadata: ObjectMeta{Name: "pumpkin-public", UID: "uid-123"},
			Status:   ServiceStatus{LoadBalancer: LoadBalancerStatus{Ingress: []LoadBalancerIngress{{IP: "203.0.113.10"}}}},
		})
	})

	mux.HandleFunc("GET /api/v1/namespaces/gcp-pumpkin/services/missing", func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusNotFound)
	})

	mux.HandleFunc("POST /api/v1/namespaces/gcp-pumpkin/services", func(w http.ResponseWriter, r *http.Request) {
		var svc Service
		if err := json.NewDecoder(r.Body).Decode(&svc); err != nil {
			t.Fatalf("decode create service: %v", err)
		}
		if svc.Metadata.Name == "duplicate" {
			w.WriteHeader(http.StatusConflict)
			return
		}
		svc.Metadata.UID = "uid-created"
		w.WriteHeader(http.StatusCreated)
		_ = json.NewEncoder(w).Encode(svc)
	})

	mux.HandleFunc("DELETE /api/v1/namespaces/gcp-pumpkin/services/pumpkin-public", func(w http.ResponseWriter, r *http.Request) {
		raw, _ := io.ReadAll(r.Body)
		var opts deleteOptions
		if err := json.Unmarshal(raw, &opts); err != nil {
			t.Fatalf("decode delete options: %v", err)
		}
		if opts.Preconditions == nil || opts.Preconditions.UID != "uid-123" {
			w.WriteHeader(http.StatusConflict)
			return
		}
		w.WriteHeader(http.StatusOK)
	})

	srv := httptest.NewServer(mux)
	defer srv.Close()

	client, err := NewRESTClient(RESTClientOptions{
		BaseURL:    srv.URL,
		Tokens:     StaticTokenProvider{BearerToken: "test-token"},
		HTTPClient: srv.Client(),
	})
	if err != nil {
		t.Fatalf("NewRESTClient: %v", err)
	}

	ctx := context.Background()

	sts, err := client.GetStatefulSet(ctx, "gcp-pumpkin", "pumpkin")
	if err != nil || sts.DesiredReplicas() != 1 || sts.Status.ReadyReplicas != 1 {
		t.Fatalf("GetStatefulSet = %+v, err=%v", sts, err)
	}

	if err := client.ScaleStatefulSet(ctx, "gcp-pumpkin", "pumpkin", 1); err != nil {
		t.Fatalf("ScaleStatefulSet: %v", err)
	}

	pods, err := client.ListPods(ctx, "gcp-pumpkin", "app.kubernetes.io/name=pumpkin")
	if err != nil || len(pods) != 1 || pods[0].Metadata.Name != "pumpkin-0" {
		t.Fatalf("ListPods = %+v, err=%v", pods, err)
	}

	svc, err := client.GetService(ctx, "gcp-pumpkin", "pumpkin-public")
	if err != nil || svc.Metadata.UID != "uid-123" {
		t.Fatalf("GetService = %+v, err=%v", svc, err)
	}

	if _, err := client.GetService(ctx, "gcp-pumpkin", "missing"); !errors.Is(err, ErrNotFound) {
		t.Fatalf("GetService missing err = %v, want ErrNotFound", err)
	}

	created, err := client.CreateService(ctx, "gcp-pumpkin", &Service{Metadata: ObjectMeta{Name: "pumpkin-public"}})
	if err != nil || created.Metadata.UID != "uid-created" {
		t.Fatalf("CreateService = %+v, err=%v", created, err)
	}

	if _, err := client.CreateService(ctx, "gcp-pumpkin", &Service{Metadata: ObjectMeta{Name: "duplicate"}}); !errors.Is(err, ErrAlreadyExists) {
		t.Fatalf("CreateService duplicate err = %v, want ErrAlreadyExists", err)
	}

	if err := client.DeleteService(ctx, "gcp-pumpkin", "pumpkin-public", "uid-123"); err != nil {
		t.Fatalf("DeleteService valid uid: %v", err)
	}

	if err := client.DeleteService(ctx, "gcp-pumpkin", "pumpkin-public", "uid-stale"); !errors.Is(err, ErrConflict) {
		t.Fatalf("DeleteService stale uid err = %v, want ErrConflict", err)
	}
}

func TestMetadataAndFileTokenProviders(t *testing.T) {
	var calls atomic.Int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Metadata-Flavor") != "Google" {
			t.Errorf("missing Metadata-Flavor header")
		}
		n := calls.Add(1)
		_ = json.NewEncoder(w).Encode(metadataTokenResponse{
			AccessToken: "tok-" + string(rune('0'+n)),
			ExpiresIn:   300,
			TokenType:   "Bearer",
		})
	}))
	defer srv.Close()

	now := time.Date(2026, 12, 23, 18, 0, 0, 0, time.UTC)
	mtp := &MetadataTokenProvider{
		URL:        srv.URL,
		HTTPClient: srv.Client(),
		Now:        func() time.Time { return now },
	}

	tok1, err := mtp.Token(context.Background())
	if err != nil || tok1 != "tok-1" {
		t.Fatalf("first metadata token = %q, err=%v", tok1, err)
	}
	tok2, err := mtp.Token(context.Background())
	if err != nil || tok2 != "tok-1" || calls.Load() != 1 {
		t.Fatalf("expected cached token, got %q calls=%d err=%v", tok2, calls.Load(), err)
	}

	// Advance into refresh window (< 60s left).
	now = now.Add(250 * time.Second)
	tok3, err := mtp.Token(context.Background())
	if err != nil || tok3 != "tok-2" || calls.Load() != 2 {
		t.Fatalf("expected refreshed token, got %q calls=%d err=%v", tok3, calls.Load(), err)
	}

	// FileTokenProvider
	tmp := filepath.Join(t.TempDir(), "token")
	if err := os.WriteFile(tmp, []byte("file-secret-token\n"), 0o600); err != nil {
		t.Fatalf("write temp token: %v", err)
	}
	ftok, err := (FileTokenProvider{Path: tmp}).Token(context.Background())
	if err != nil || ftok != "file-secret-token" {
		t.Fatalf("FileTokenProvider = %q, err=%v", ftok, err)
	}
}
