package main

import (
	"bytes"
	"cmp"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net"
	"net/http"
	"net/url"
	"os"
	"regexp"
	"strings"
	"time"

	secretmanager "cloud.google.com/go/secretmanager/apiv1"
	"cloud.google.com/go/secretmanager/apiv1/secretmanagerpb"
	compute "google.golang.org/api/compute/v1"
)

const recordTTL = 60

var nodeNameRe = regexp.MustCompile(`^[a-z0-9-]+$`)

type cfRecord struct {
	ID      string `json:"id,omitempty"`
	Type    string `json:"type"`
	Name    string `json:"name"`
	Content string `json:"content"`
	TTL     int    `json:"ttl"`
	Proxied bool   `json:"proxied"`
}

type syncer struct {
	zoneName, recordName, cfBaseURL string
	httpClient                      *http.Client
	lookupNodeIP                    func(context.Context, string) (string, error)
	getToken                        func(context.Context) (string, error)
}

func (s *syncer) routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) { _, _ = w.Write([]byte("ok")) })
	mux.HandleFunc("POST /{$}", s.handleEvent)
	return mux
}

func extractNodeName(body []byte) string {
	type req struct{ Target struct{ Name string } }
	type log struct{ Request req }
	var e struct {
		Data         struct{ ProtoPayload log }
		ProtoPayload log
		Request      req
	}
	if json.Unmarshal(body, &e) != nil {
		return ""
	}
	return cmp.Or(e.ProtoPayload.Request.Target.Name, e.Data.ProtoPayload.Request.Target.Name, e.Request.Target.Name)
}

func (s *syncer) handleEvent(w http.ResponseWriter, r *http.Request) {
	body, err := io.ReadAll(io.LimitReader(r.Body, 1<<20))
	if err != nil {
		http.Error(w, "failed reading body", http.StatusBadRequest)
		return
	}
	nodeName := extractNodeName(body)
	if nodeName == "" || !nodeNameRe.MatchString(nodeName) {
		slog.Warn("ignoring event without valid target node name", "node", nodeName)
		w.WriteHeader(http.StatusNoContent)
		return
	}
	ipv4, updated, err := s.syncNode(r.Context(), nodeName)
	if err != nil {
		slog.Error("DNS sync failed", "node", nodeName, "record", s.recordName, "error", err)
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	slog.Info("DNS sync complete", "node", nodeName, "record", s.recordName, "ipv4", ipv4, "updated", updated)
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]any{"record": s.recordName, "ipv4": ipv4, "updated": updated})
}

func (s *syncer) syncNode(ctx context.Context, nodeName string) (string, bool, error) {
	rawIP, err := s.lookupNodeIP(ctx, nodeName)
	if err != nil {
		return "", false, fmt.Errorf("node IPv4 lookup: %w", err)
	}
	parsed := net.ParseIP(rawIP)
	if parsed == nil || parsed.To4() == nil {
		return "", false, fmt.Errorf("invalid IPv4 %q for node %s", rawIP, nodeName)
	}
	ipv4 := parsed.To4().String()
	token, err := s.getToken(ctx)
	if err != nil {
		return "", false, fmt.Errorf("secret lookup: %w", err)
	}

	var zones []struct{ ID string }
	if err := s.cfDo(ctx, http.MethodGet, "/zones?name="+url.QueryEscape(s.zoneName), token, nil, &zones); err != nil {
		return "", false, err
	}
	if len(zones) == 0 {
		return "", false, fmt.Errorf("cloudflare zone %q not found", s.zoneName)
	}
	base := "/zones/" + url.PathEscape(zones[0].ID) + "/dns_records"

	var records []cfRecord
	if err := s.cfDo(ctx, http.MethodGet, base+"?type=A&name="+url.QueryEscape(s.recordName), token, nil, &records); err != nil {
		return "", false, err
	}
	desired := cfRecord{Type: "A", Name: s.recordName, Content: ipv4, TTL: recordTTL, Proxied: false}
	if len(records) > 0 {
		if cur := records[0]; cur.Content == ipv4 && cur.TTL == recordTTL && !cur.Proxied {
			return ipv4, false, nil
		}
		err = s.cfDo(ctx, http.MethodPut, base+"/"+url.PathEscape(records[0].ID), token, desired, nil)
		return ipv4, err == nil, err
	}
	err = s.cfDo(ctx, http.MethodPost, base, token, desired, nil)
	return ipv4, err == nil, err
}

func (s *syncer) cfDo(ctx context.Context, method, path, token string, payload, result any) error {
	var body io.Reader
	if payload != nil {
		b, err := json.Marshal(payload)
		if err != nil {
			return err
		}
		body = bytes.NewReader(b)
	}
	req, err := http.NewRequestWithContext(ctx, method, s.cfBaseURL+path, body)
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Content-Type", "application/json")
	resp, err := s.httpClient.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()

	var out struct {
		Success bool
		Errors  []any
		Result  json.RawMessage
	}
	if err := json.NewDecoder(io.LimitReader(resp.Body, 1<<20)).Decode(&out); err != nil {
		return fmt.Errorf("cloudflare %s %s (status %d): %w", method, path, resp.StatusCode, err)
	}
	if resp.StatusCode >= 300 || !out.Success {
		return fmt.Errorf("cloudflare %s %s failed (status %d): %v", method, path, resp.StatusCode, out.Errors)
	}
	if result != nil {
		return json.Unmarshal(out.Result, result)
	}
	return nil
}

func lookupGCEExternalIPv4(ctx context.Context, svc *compute.Service, project, nodeName string) (string, error) {
	if !nodeNameRe.MatchString(nodeName) {
		return "", fmt.Errorf("invalid node name %q", nodeName)
	}
	var found string
	errFound := errors.New("found")
	err := svc.Instances.AggregatedList(project).Filter(fmt.Sprintf(`name = "%s"`, nodeName)).
		Pages(ctx, func(page *compute.InstanceAggregatedList) error {
			for _, scoped := range page.Items {
				for _, inst := range scoped.Instances {
					if inst.Name == nodeName && len(inst.NetworkInterfaces) > 0 && len(inst.NetworkInterfaces[0].AccessConfigs) > 0 {
						if p := net.ParseIP(inst.NetworkInterfaces[0].AccessConfigs[0].NatIP); p != nil && p.To4() != nil {
							found = p.To4().String()
							return errFound
						}
					}
				}
			}
			return nil
		})
	if err != nil && !errors.Is(err, errFound) {
		return "", err
	}
	if found == "" {
		return "", fmt.Errorf("instance %q has no external IPv4", nodeName)
	}
	return found, nil
}

func main() {
	slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stdout, nil)))
	die := func(err error) {
		if err != nil && !errors.Is(err, http.ErrServerClosed) {
			slog.Error("fatal", "error", err)
			os.Exit(1)
		}
	}
	project, secretName := strings.TrimSpace(os.Getenv("GCP_PROJECT_ID")), strings.TrimSpace(os.Getenv("CLOUDFLARE_TOKEN_SECRET"))
	if project == "" || secretName == "" {
		die(errors.New("GCP_PROJECT_ID and CLOUDFLARE_TOKEN_SECRET are required"))
	}
	ctx := context.Background()
	computeSvc, err := compute.NewService(ctx)
	die(err)
	smClient, err := secretmanager.NewClient(ctx)
	die(err)
	defer smClient.Close()

	s := &syncer{
		zoneName:   cmp.Or(strings.TrimSpace(os.Getenv("CLOUDFLARE_ZONE_NAME")), "michalek.sh"),
		recordName: cmp.Or(strings.TrimSpace(os.Getenv("CLOUDFLARE_RECORD_NAME")), "mc.michalek.sh"),
		cfBaseURL:  "https://api.cloudflare.com/client/v4",
		httpClient: &http.Client{Timeout: 15 * time.Second},
		lookupNodeIP: func(ctx context.Context, node string) (string, error) {
			return lookupGCEExternalIPv4(ctx, computeSvc, project, node)
		},
		getToken: func(ctx context.Context) (string, error) {
			res, err := smClient.AccessSecretVersion(ctx, &secretmanagerpb.AccessSecretVersionRequest{Name: secretName})
			if err != nil {
				return "", err
			}
			if tok := strings.TrimSpace(string(res.GetPayload().GetData())); tok != "" {
				return tok, nil
			}
			return "", errors.New("empty Cloudflare token secret")
		},
	}
	port := cmp.Or(strings.TrimSpace(os.Getenv("PORT")), "8080")
	srv := &http.Server{Addr: ":" + port, Handler: s.routes(), ReadHeaderTimeout: 10 * time.Second, ReadTimeout: 15 * time.Second, WriteTimeout: 30 * time.Second}
	slog.Info("listening", "port", port, "zone", s.zoneName, "record", s.recordName)
	die(srv.ListenAndServe())
}
