package main

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	compute "google.golang.org/api/compute/v1"
	"google.golang.org/api/option"
)

const sampleEvent = `{"protoPayload":{"request":{"target":{"name":"gk3-pumpkin-1"}}}}`

func postEvent(h http.Handler, body string) *httptest.ResponseRecorder {
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/", strings.NewReader(body)))
	return rec
}

func TestExtractNodeNameAndIgnored(t *testing.T) {
	for _, tc := range []struct{ body, want string }{
		{`{"protoPayload":{"request":{"target":{"name":"gk3-node-1"}}}}`, "gk3-node-1"},
		{`{"data":{"protoPayload":{"request":{"target":{"name":"gk3-node-2"}}}}}`, "gk3-node-2"},
		{`{"request":{"target":{"name":"gk3-node-3"}}}`, "gk3-node-3"},
		{`{"protoPayload":{"methodName":"io.k8s.core.v1.pods.binding.create"}}`, ""},
		{`{not-json`, ""},
	} {
		if got := extractNodeName([]byte(tc.body)); got != tc.want {
			t.Fatalf("extractNodeName(%s) = %q, want %q", tc.body, got, tc.want)
		}
	}

	called := false
	h := (&syncer{
		lookupNodeIP: func(context.Context, string) (string, error) { called = true; return "", nil },
		getToken:     func(context.Context) (string, error) { called = true; return "", nil },
	}).routes()

	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/healthz", nil))
	if rec.Code != http.StatusOK || rec.Body.String() != "ok" {
		t.Fatalf("healthz = %d %q", rec.Code, rec.Body.String())
	}
	for _, body := range []string{`{}`, `{"protoPayload":{"request":{"target":{"name":"bad_node\"x"}}}}`} {
		if rec := postEvent(h, body); rec.Code != http.StatusNoContent {
			t.Fatalf("body %s: status = %d, want 204", body, rec.Code)
		}
	}
	if called {
		t.Fatal("ignored events must not invoke lookup or secret manager")
	}
}

func TestHandleEventCloudflareLifecycle(t *testing.T) {
	for _, tc := range []struct {
		name, wantMethod, wantPath string
		existing                   []cfRecord
		wantUpdated                bool
	}{
		{"create", http.MethodPost, "/zones/z1/dns_records", nil, true},
		{"update ip", http.MethodPut, "/zones/z1/dns_records/r1", []cfRecord{{ID: "r1", Type: "A", Name: "mc.michalek.sh", Content: "1.1.1.1", TTL: 60}}, true},
		{"update drift", http.MethodPut, "/zones/z1/dns_records/r1", []cfRecord{{ID: "r1", Type: "A", Name: "mc.michalek.sh", Content: "34.159.1.2", TTL: 300, Proxied: true}}, true},
		{"noop", "", "", []cfRecord{{ID: "r1", Type: "A", Name: "mc.michalek.sh", Content: "34.159.1.2", TTL: 60}}, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			var gotMethod, gotPath string
			var written cfRecord
			cf := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.Header.Get("Authorization") != "Bearer cf-tok" {
					http.Error(w, "unauthorized", http.StatusUnauthorized)
					return
				}
				switch {
				case r.Method == http.MethodGet && r.URL.Path == "/zones":
					_, _ = w.Write([]byte(`{"success":true,"result":[{"id":"z1"}]}`))
				case r.Method == http.MethodGet && r.URL.Path == "/zones/z1/dns_records":
					_ = json.NewEncoder(w).Encode(map[string]any{"success": true, "result": tc.existing})
				default:
					gotMethod, gotPath = r.Method, r.URL.Path
					_ = json.NewDecoder(r.Body).Decode(&written)
					_, _ = w.Write([]byte(`{"success":true,"result":{}}`))
				}
			}))
			defer cf.Close()

			s := &syncer{
				zoneName: "michalek.sh", recordName: "mc.michalek.sh", cfBaseURL: cf.URL, httpClient: cf.Client(),
				lookupNodeIP: func(context.Context, string) (string, error) { return "34.159.1.2", nil },
				getToken:     func(context.Context) (string, error) { return "cf-tok", nil },
			}
			rec := postEvent(s.routes(), sampleEvent)
			var resp struct {
				Record, IPv4 string
				Updated      bool
			}
			if rec.Code != http.StatusOK || json.NewDecoder(rec.Body).Decode(&resp) != nil || resp.Record != "mc.michalek.sh" || resp.IPv4 != "34.159.1.2" || resp.Updated != tc.wantUpdated {
				t.Fatalf("status=%d resp=%+v want updated=%v", rec.Code, resp, tc.wantUpdated)
			}
			if gotMethod != tc.wantMethod || gotPath != tc.wantPath {
				t.Fatalf("write = %s %s, want %s %s", gotMethod, gotPath, tc.wantMethod, tc.wantPath)
			}
			if tc.wantUpdated && (written.Type != "A" || written.Content != "34.159.1.2" || written.TTL != 60 || written.Proxied) {
				t.Fatalf("written = %+v", written)
			}
		})
	}
}

func TestHandleEventErrorsAndGCELookup(t *testing.T) {
	cfErr := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		http.Error(w, `{"success":false,"errors":["boom"]}`, http.StatusInternalServerError)
	}))
	defer cfErr.Close()

	okIP := func(context.Context, string) (string, error) { return "34.159.1.2", nil }
	okTok := func(context.Context) (string, error) { return "cf-tok", nil }
	for _, s := range []*syncer{
		{lookupNodeIP: func(context.Context, string) (string, error) { return "", errors.New("missing") }},
		{lookupNodeIP: func(context.Context, string) (string, error) { return "2001:db8::1", nil }},
		{lookupNodeIP: okIP, getToken: func(context.Context) (string, error) { return "", errors.New("no secret") }},
		{zoneName: "michalek.sh", recordName: "mc.michalek.sh", cfBaseURL: cfErr.URL, httpClient: cfErr.Client(), lookupNodeIP: okIP, getToken: okTok},
	} {
		if rec := postEvent(s.routes(), sampleEvent); rec.Code != http.StatusInternalServerError {
			t.Fatalf("status = %d, want 500", rec.Code)
		}
	}

	gce := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		body := `{"items":{}}`
		if r.URL.Query().Get("filter") == `name = "gk3-pumpkin-1"` {
			body = `{"items":{"zones/europe-west3-a":{"instances":[{"name":"gk3-pumpkin-1","networkInterfaces":[{"accessConfigs":[{"natIP":"34.159.10.20"}]}]}]}}}`
		}
		_, _ = w.Write([]byte(body))
	}))
	defer gce.Close()

	svc, err := compute.NewService(context.Background(), option.WithEndpoint(gce.URL), option.WithoutAuthentication())
	if err != nil {
		t.Fatal(err)
	}
	if ip, err := lookupGCEExternalIPv4(context.Background(), svc, "pumpkin", "gk3-pumpkin-1"); err != nil || ip != "34.159.10.20" {
		t.Fatalf("lookup = (%q, %v)", ip, err)
	}
	if _, err := lookupGCEExternalIPv4(context.Background(), svc, "pumpkin", "gk3-missing"); err == nil {
		t.Fatal("expected error for missing instance")
	}
}
