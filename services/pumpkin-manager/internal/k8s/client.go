package k8s

import (
	"bytes"
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"strings"
	"time"
)

var (
	// ErrNotFound is returned when a Kubernetes resource does not exist (HTTP 404).
	ErrNotFound = errors.New("kubernetes resource not found")
	// ErrAlreadyExists is returned when creating a resource that already exists (HTTP 409).
	ErrAlreadyExists = errors.New("kubernetes resource already exists")
	// ErrConflict is returned when a precondition or optimistic concurrency check fails (HTTP 409/412).
	ErrConflict = errors.New("kubernetes resource conflict")
)

const maxAPIResponseBytes = 2 << 20 // 2 MiB

// Client defines the minimal set of Kubernetes operations needed by pumpkin-manager.
type Client interface {
	GetStatefulSet(ctx context.Context, namespace, name string) (*StatefulSet, error)
	ScaleStatefulSet(ctx context.Context, namespace, name string, replicas int32) error
	ListPods(ctx context.Context, namespace, labelSelector string) ([]Pod, error)
	GetService(ctx context.Context, namespace, name string) (*Service, error)
	CreateService(ctx context.Context, namespace string, svc *Service) (*Service, error)
	DeleteService(ctx context.Context, namespace, name, uid string) error
}

// ObjectMeta represents the common Kubernetes metadata fields used by pumpkin-manager.
type ObjectMeta struct {
	Name              string            `json:"name,omitempty"`
	Namespace         string            `json:"namespace,omitempty"`
	UID               string            `json:"uid,omitempty"`
	ResourceVersion   string            `json:"resourceVersion,omitempty"`
	Labels            map[string]string `json:"labels,omitempty"`
	Annotations       map[string]string `json:"annotations,omitempty"`
	CreationTimestamp *time.Time        `json:"creationTimestamp,omitempty"`
	DeletionTimestamp *time.Time        `json:"deletionTimestamp,omitempty"`
}

// StatefulSet models the subset of apps/v1 StatefulSet inspected by pumpkin-manager.
type StatefulSet struct {
	Metadata ObjectMeta        `json:"metadata"`
	Spec     StatefulSetSpec   `json:"spec"`
	Status   StatefulSetStatus `json:"status"`
}

// StatefulSetSpec holds desired StatefulSet replica count.
type StatefulSetSpec struct {
	Replicas *int32 `json:"replicas,omitempty"`
}

// DesiredReplicas returns the desired replica count, defaulting to 1 per Kubernetes semantics when nil.
func (s *StatefulSet) DesiredReplicas() int32 {
	if s == nil || s.Spec.Replicas == nil {
		return 1
	}
	return *s.Spec.Replicas
}

// StatefulSetStatus holds observed StatefulSet readiness.
type StatefulSetStatus struct {
	Replicas           int32 `json:"replicas"`
	ReadyReplicas      int32 `json:"readyReplicas"`
	ObservedGeneration int64 `json:"observedGeneration"`
}

// PodList is the response wrapper for listing v1 Pods.
type PodList struct {
	Items []Pod `json:"items"`
}

// Pod models the subset of v1 Pod inspected for readiness and safe diagnostics.
type Pod struct {
	Metadata ObjectMeta `json:"metadata"`
	Status   PodStatus  `json:"status"`
}

// PodStatus holds Pod phase, conditions, and container statuses.
type PodStatus struct {
	Phase                 string            `json:"phase"`
	Conditions            []PodCondition    `json:"conditions"`
	InitContainerStatuses []ContainerStatus `json:"initContainerStatuses"`
	ContainerStatuses     []ContainerStatus `json:"containerStatuses"`
}

// PodCondition represents a single Pod condition entry.
type PodCondition struct {
	Type    string `json:"type"`
	Status  string `json:"status"`
	Reason  string `json:"reason,omitempty"`
	Message string `json:"message,omitempty"`
}

// ContainerStatus models container readiness and failure state.
type ContainerStatus struct {
	Name         string         `json:"name"`
	Ready        bool           `json:"ready"`
	RestartCount int32          `json:"restartCount"`
	State        ContainerState `json:"state"`
}

// ContainerState captures waiting or terminated container details.
type ContainerState struct {
	Waiting    *ContainerStateWaiting    `json:"waiting,omitempty"`
	Terminated *ContainerStateTerminated `json:"terminated,omitempty"`
}

// ContainerStateWaiting holds the waiting reason of a container.
type ContainerStateWaiting struct {
	Reason  string `json:"reason,omitempty"`
	Message string `json:"message,omitempty"`
}

// ContainerStateTerminated holds the terminated reason and exit code of a container.
type ContainerStateTerminated struct {
	Reason   string `json:"reason,omitempty"`
	ExitCode int32  `json:"exitCode,omitempty"`
}

// Service models the subset of v1 Service created and observed by pumpkin-manager.
type Service struct {
	APIVersion string        `json:"apiVersion,omitempty"`
	Kind       string        `json:"kind,omitempty"`
	Metadata   ObjectMeta    `json:"metadata"`
	Spec       ServiceSpec   `json:"spec"`
	Status     ServiceStatus `json:"status,omitempty"`
}

// ServiceSpec defines LoadBalancer Service selector and ports.
type ServiceSpec struct {
	Type     string            `json:"type,omitempty"`
	Selector map[string]string `json:"selector,omitempty"`
	Ports    []ServicePort     `json:"ports,omitempty"`
}

// ServicePort defines a single TCP/UDP port on a Service.
type ServicePort struct {
	Name       string `json:"name,omitempty"`
	Protocol   string `json:"protocol,omitempty"`
	Port       int32  `json:"port"`
	TargetPort int32  `json:"targetPort"`
}

// ServiceStatus captures LoadBalancer ingress endpoints.
type ServiceStatus struct {
	LoadBalancer LoadBalancerStatus `json:"loadBalancer,omitempty"`
}

// LoadBalancerStatus holds assigned ingress entries.
type LoadBalancerStatus struct {
	Ingress []LoadBalancerIngress `json:"ingress,omitempty"`
}

// LoadBalancerIngress holds an assigned external IP or hostname.
type LoadBalancerIngress struct {
	IP       string `json:"ip,omitempty"`
	Hostname string `json:"hostname,omitempty"`
}

// RESTClient is a minimal HTTP client talking directly to the Kubernetes REST API.
type RESTClient struct {
	baseURL    string
	httpClient *http.Client
	tokens     TokenProvider
}

// RESTClientOptions configures a RESTClient.
type RESTClientOptions struct {
	BaseURL    string
	CACertPEM  string
	CACertFile string
	Tokens     TokenProvider
	HTTPClient *http.Client
}

// NewRESTClient constructs a Kubernetes RESTClient with optional custom CA roots.
func NewRESTClient(opts RESTClientOptions) (*RESTClient, error) {
	if strings.TrimSpace(opts.BaseURL) == "" {
		return nil, errors.New("kubernetes api base url is required")
	}
	if opts.Tokens == nil {
		return nil, errors.New("kubernetes token provider is required")
	}

	client := opts.HTTPClient
	if client == nil {
		tlsCfg := &tls.Config{MinVersion: tls.VersionTLS12}
		if opts.CACertPEM != "" || opts.CACertFile != "" {
			pemBytes := []byte(opts.CACertPEM)
			if len(pemBytes) == 0 {
				var err error
				pemBytes, err = os.ReadFile(opts.CACertFile)
				if err != nil {
					return nil, fmt.Errorf("read kube ca cert file: %w", err)
				}
			}
			pool, err := x509.SystemCertPool()
			if err != nil || pool == nil {
				pool = x509.NewCertPool()
			}
			if !pool.AppendCertsFromPEM(pemBytes) {
				return nil, errors.New("failed to parse kube ca cert pem")
			}
			tlsCfg.RootCAs = pool
		}
		client = &http.Client{
			Timeout: 10 * time.Second,
			Transport: &http.Transport{
				TLSClientConfig: tlsCfg,
			},
		}
	}

	return &RESTClient{
		baseURL:    strings.TrimRight(opts.BaseURL, "/"),
		httpClient: client,
		tokens:     opts.Tokens,
	}, nil
}

// GetStatefulSet fetches apps/v1 StatefulSet.
func (c *RESTClient) GetStatefulSet(ctx context.Context, namespace, name string) (*StatefulSet, error) {
	path := fmt.Sprintf("/apis/apps/v1/namespaces/%s/statefulsets/%s", url.PathEscape(namespace), url.PathEscape(name))
	var sts StatefulSet
	if err := c.doJSON(ctx, http.MethodGet, path, "", nil, &sts); err != nil {
		return nil, err
	}
	return &sts, nil
}

// ScaleStatefulSet patches the /scale subresource of a StatefulSet.
func (c *RESTClient) ScaleStatefulSet(ctx context.Context, namespace, name string, replicas int32) error {
	path := fmt.Sprintf("/apis/apps/v1/namespaces/%s/statefulsets/%s/scale", url.PathEscape(namespace), url.PathEscape(name))
	payload := map[string]any{
		"spec": map[string]any{
			"replicas": replicas,
		},
	}
	return c.doJSON(ctx, http.MethodPatch, path, "application/merge-patch+json", payload, nil)
}

// ListPods lists v1 Pods matching labelSelector.
func (c *RESTClient) ListPods(ctx context.Context, namespace, labelSelector string) ([]Pod, error) {
	path := fmt.Sprintf("/api/v1/namespaces/%s/pods", url.PathEscape(namespace))
	if labelSelector != "" {
		path += "?labelSelector=" + url.QueryEscape(labelSelector)
	}
	var list PodList
	if err := c.doJSON(ctx, http.MethodGet, path, "", nil, &list); err != nil {
		return nil, err
	}
	return list.Items, nil
}

// GetService fetches a v1 Service.
func (c *RESTClient) GetService(ctx context.Context, namespace, name string) (*Service, error) {
	path := fmt.Sprintf("/api/v1/namespaces/%s/services/%s", url.PathEscape(namespace), url.PathEscape(name))
	var svc Service
	if err := c.doJSON(ctx, http.MethodGet, path, "", nil, &svc); err != nil {
		return nil, err
	}
	return &svc, nil
}

// CreateService creates a v1 Service.
func (c *RESTClient) CreateService(ctx context.Context, namespace string, svc *Service) (*Service, error) {
	path := fmt.Sprintf("/api/v1/namespaces/%s/services", url.PathEscape(namespace))
	var created Service
	if err := c.doJSON(ctx, http.MethodPost, path, "application/json", svc, &created); err != nil {
		return nil, err
	}
	return &created, nil
}

type deleteOptions struct {
	APIVersion        string         `json:"apiVersion"`
	Kind              string         `json:"kind"`
	PropagationPolicy string         `json:"propagationPolicy"`
	Preconditions     *preconditions `json:"preconditions,omitempty"`
}

type preconditions struct {
	UID string `json:"uid,omitempty"`
}

// DeleteService deletes a v1 Service, optionally enforcing a UID precondition to prevent racing a new start.
func (c *RESTClient) DeleteService(ctx context.Context, namespace, name, uid string) error {
	path := fmt.Sprintf("/api/v1/namespaces/%s/services/%s", url.PathEscape(namespace), url.PathEscape(name))
	opts := deleteOptions{
		APIVersion:        "v1",
		Kind:              "DeleteOptions",
		PropagationPolicy: "Background",
	}
	if uid != "" {
		opts.Preconditions = &preconditions{UID: uid}
	}
	return c.doJSON(ctx, http.MethodDelete, path, "application/json", opts, nil)
}

func (c *RESTClient) doJSON(ctx context.Context, method, path, contentType string, body any, out any) error {
	token, err := c.tokens.Token(ctx)
	if err != nil {
		return fmt.Errorf("acquire kubernetes token: %w", err)
	}

	var bodyReader io.Reader
	if body != nil {
		encoded, err := json.Marshal(body)
		if err != nil {
			return fmt.Errorf("marshal request body: %w", err)
		}
		bodyReader = bytes.NewReader(encoded)
	}

	req, err := http.NewRequestWithContext(ctx, method, c.baseURL+path, bodyReader)
	if err != nil {
		return fmt.Errorf("create request: %w", err)
	}
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Accept", "application/json")
	if contentType != "" {
		req.Header.Set("Content-Type", contentType)
	}

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return fmt.Errorf("kubernetes api %s %s: %w", method, path, err)
	}
	defer resp.Body.Close()

	respBody, err := io.ReadAll(io.LimitReader(resp.Body, maxAPIResponseBytes))
	if err != nil {
		return fmt.Errorf("read kubernetes response: %w", err)
	}

	switch resp.StatusCode {
	case http.StatusOK, http.StatusCreated, http.StatusAccepted:
		if out != nil && len(respBody) > 0 {
			if err := json.Unmarshal(respBody, out); err != nil {
				return fmt.Errorf("decode kubernetes response: %w", err)
			}
		}
		return nil
	case http.StatusNotFound:
		return ErrNotFound
	case http.StatusConflict:
		if method == http.MethodPost {
			return ErrAlreadyExists
		}
		return ErrConflict
	case http.StatusPreconditionFailed:
		return ErrConflict
	default:
		return fmt.Errorf("kubernetes api %s %s returned status %d", method, path, resp.StatusCode)
	}
}
