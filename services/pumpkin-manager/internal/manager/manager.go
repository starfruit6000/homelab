package manager

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"log/slog"
	"net"
	"net/http"
	"strconv"
	"sync"
	"time"

	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/config"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/k8s"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/mcprobe"
)

const (
	LabelAppName      = "app.kubernetes.io/name"
	LabelAppComponent = "app.kubernetes.io/component"
	LabelManagedBy    = "app.kubernetes.io/managed-by"

	ValueAppName      = "pumpkin"
	ValueAppComponent = "public-endpoint"
	ValueManagedBy    = "pumpkin-manager"

	AnnotationSessionStartedAt = "pumpkin.michalek.sh/session-started-at"
	AnnotationSessionID        = "pumpkin.michalek.sh/session-id"
)

const (
	StateOffline  = "offline"
	StateStarting = "starting"
	StateOnline   = "online"
	StateFailed   = "failed"

	StageStopped           = "stopped"
	StageProvisioningPod   = "provisioning_pod"
	StageAwaitingIP        = "awaiting_ip"
	StageStartingMinecraft = "starting_minecraft"
	StageReady             = "ready"
	StageStartupTimeout    = "startup_timeout"
	StageError             = "error"
)

var (
	// ErrClusterUnavailable indicates a transient Kubernetes API failure.
	ErrClusterUnavailable = errors.New("cluster unavailable")
	// ErrEndpointTearingDown indicates the previous public Service is still being removed.
	ErrEndpointTearingDown = errors.New("public endpoint tearing down")
	// ErrFailedStartupAwaitingCleanup indicates an existing failed startup must be cleaned up before retrying.
	ErrFailedStartupAwaitingCleanup = errors.New("failed startup awaiting cleanup")
)

// StatusResponse is the JSON payload returned by GET /v1/status and POST /v1/start.
type StatusResponse struct {
	State     string `json:"state"`
	Address   string `json:"address,omitempty"`
	Host      string `json:"host,omitempty"`
	Port      int    `json:"port,omitempty"`
	SessionID string `json:"sessionId,omitempty"`
	StartedAt string `json:"startedAt,omitempty"`
	Stage     string `json:"stage"`
	Message   string `json:"message"`
}

// CleanupResponse is the JSON payload returned by POST /internal/cleanup.
type CleanupResponse struct {
	Action     string `json:"action"`
	Reason     string `json:"reason"`
	Orphaned   bool   `json:"orphaned,omitempty"`
	Service    string `json:"service,omitempty"`
	AgeSeconds int64  `json:"ageSeconds,omitempty"`
}

// Manager coordinates Pumpkin StatefulSet scaling, temporary LoadBalancer lifecycle,
// readiness checks, and scheduled cleanup.
type Manager struct {
	cfg     config.Config
	kube    k8s.Client
	prober  mcprobe.Prober
	logger  *slog.Logger
	now     func() time.Time
	randHex func(nBytes int) (string, error)

	startMu sync.Mutex
}

// Options configures optional overrides for testing.
type Options struct {
	Now     func() time.Time
	RandHex func(nBytes int) (string, error)
	Logger  *slog.Logger
}

// New constructs a Manager.
func New(cfg config.Config, kube k8s.Client, prober mcprobe.Prober, opts Options) *Manager {
	nowFn := opts.Now
	if nowFn == nil {
		nowFn = time.Now
	}
	randFn := opts.RandHex
	if randFn == nil {
		randFn = randomHex
	}
	logger := opts.Logger
	if logger == nil {
		logger = slog.Default()
	}
	return &Manager{
		cfg:     cfg,
		kube:    kube,
		prober:  prober,
		logger:  logger,
		now:     nowFn,
		randHex: randFn,
	}
}

// Status inspects cluster state and returns the current server status without mutating anything.
func (m *Manager) Status(ctx context.Context) (StatusResponse, error) {
	sts, err := m.kube.GetStatefulSet(ctx, m.cfg.KubeNamespace, m.cfg.KubeStatefulSetName)
	if err != nil {
		m.logger.Error("failed to get statefulset for status", "err", err)
		return StatusResponse{}, ErrClusterUnavailable
	}

	if sts.DesiredReplicas() == 0 {
		return StatusResponse{
			State:   StateOffline,
			Stage:   StageStopped,
			Message: "Server is offline.",
		}, nil
	}

	svc, err := m.getPublicService(ctx)
	if err != nil {
		m.logger.Error("failed to get public service for status", "err", err)
		return StatusResponse{}, ErrClusterUnavailable
	}

	return m.evaluateRunningStatus(ctx, sts, svc)
}

// Start idempotently scales Pumpkin to 1 replica and ensures the temporary public Service exists.
// It returns the HTTP status code (200 OK if already online, 202 Accepted if starting) and status payload.
func (m *Manager) Start(ctx context.Context) (int, StatusResponse, error) {
	m.startMu.Lock()
	defer m.startMu.Unlock()

	sts, err := m.kube.GetStatefulSet(ctx, m.cfg.KubeNamespace, m.cfg.KubeStatefulSetName)
	if err != nil {
		m.logger.Error("failed to get statefulset for start", "err", err)
		return 0, StatusResponse{}, ErrClusterUnavailable
	}

	svc, err := m.getPublicService(ctx)
	if err != nil {
		m.logger.Error("failed to get public service for start", "err", err)
		return 0, StatusResponse{}, ErrClusterUnavailable
	}

	if svc != nil && svc.Metadata.DeletionTimestamp != nil {
		return 0, StatusResponse{}, ErrEndpointTearingDown
	}

	if sts.DesiredReplicas() >= 1 && svc != nil {
		status, err := m.evaluateRunningStatus(ctx, sts, svc)
		if err != nil {
			return 0, StatusResponse{}, err
		}
		switch status.State {
		case StateOnline:
			return http.StatusOK, status, nil
		case StateStarting:
			return http.StatusAccepted, status, nil
		case StateFailed:
			return 0, status, ErrFailedStartupAwaitingCleanup
		default:
			return http.StatusAccepted, status, nil
		}
	}

	// If replicas == 0 and a Service from a prior session is still waiting for scheduled cleanup,
	// refuse to reuse its stale session timestamp unless it was just created by an in-flight start.
	if sts.DesiredReplicas() == 0 && svc != nil {
		if age, ok := sessionAge(svc, m.now()); !ok || age >= m.cfg.StartInFlightGrace {
			return 0, StatusResponse{}, ErrEndpointTearingDown
		}
	}

	if svc == nil {
		sessionID, err := m.randHex(16)
		if err != nil {
			m.logger.Error("failed to generate session id", "err", err)
			return 0, StatusResponse{}, ErrClusterUnavailable
		}
		startedAt := m.now().UTC().Format(time.RFC3339)
		desired := m.buildPublicService(sessionID, startedAt)

		created, err := m.kube.CreateService(ctx, m.cfg.KubeNamespace, desired)
		if err != nil {
			if errors.Is(err, k8s.ErrAlreadyExists) {
				existing, getErr := m.kube.GetService(ctx, m.cfg.KubeNamespace, m.cfg.KubePublicSvcName)
				if getErr != nil {
					m.logger.Error("failed to re-fetch public service after conflict", "err", getErr)
					return 0, StatusResponse{}, ErrClusterUnavailable
				}
				if existing.Metadata.DeletionTimestamp != nil {
					return 0, StatusResponse{}, ErrEndpointTearingDown
				}
				svc = existing
			} else {
				m.logger.Error("failed to create public service", "err", err)
				return 0, StatusResponse{}, ErrClusterUnavailable
			}
		} else {
			svc = created
		}
	}

	if sts.DesiredReplicas() == 0 {
		if err := m.kube.ScaleStatefulSet(ctx, m.cfg.KubeNamespace, m.cfg.KubeStatefulSetName, 1); err != nil {
			m.logger.Error("failed to scale statefulset to 1", "err", err)
			return 0, StatusResponse{}, ErrClusterUnavailable
		}
	}

	stage := StageProvisioningPod
	if sts.Status.ReadyReplicas >= 1 {
		stage = StageAwaitingIP
	}
	startedAtStr := ""
	if ts, ok := sessionStartedAt(svc, nil); ok {
		startedAtStr = ts.UTC().Format(time.RFC3339)
	}

	return http.StatusAccepted, StatusResponse{
		State:     StateStarting,
		SessionID: svc.Metadata.Annotations[AnnotationSessionID],
		StartedAt: startedAtStr,
		Stage:     stage,
		Message:   "Server startup initiated.",
	}, nil
}

// Cleanup removes the managed temporary LoadBalancer Service after scale-down or a confirmed
// failed startup, while protecting active sessions, startup grace periods, and in-flight starts.
func (m *Manager) Cleanup(ctx context.Context) (CleanupResponse, error) {
	sts, err := m.kube.GetStatefulSet(ctx, m.cfg.KubeNamespace, m.cfg.KubeStatefulSetName)
	if err != nil {
		m.logger.Error("cleanup aborted: failed to get statefulset", "err", err)
		return CleanupResponse{}, ErrClusterUnavailable
	}

	svc, err := m.getPublicService(ctx)
	if err != nil {
		m.logger.Error("cleanup aborted: failed to get public service", "err", err)
		return CleanupResponse{}, ErrClusterUnavailable
	}
	if svc == nil {
		return CleanupResponse{
			Action: "noop",
			Reason: "no_service",
		}, nil
	}

	if svc.Metadata.Labels[LabelManagedBy] != ValueManagedBy {
		m.logger.Warn("refusing to touch unmanaged service",
			"service", svc.Metadata.Name,
			"managedBy", svc.Metadata.Labels[LabelManagedBy],
		)
		return CleanupResponse{
			Action:  "protected",
			Reason:  "unmanaged_service",
			Service: svc.Metadata.Name,
		}, nil
	}

	now := m.now()

	if svc.Metadata.DeletionTimestamp != nil {
		deletingFor := nonNegativeDuration(now.Sub(*svc.Metadata.DeletionTimestamp))
		if deletingFor >= m.cfg.OrphanDeletionThreshold {
			m.logger.Warn("orphaned service deletion stalled",
				"service", svc.Metadata.Name,
				"uid", svc.Metadata.UID,
				"deletingForSeconds", int64(deletingFor.Seconds()),
			)
			return CleanupResponse{
				Action:     "orphan_warning",
				Reason:     "service_deletion_stalled",
				Orphaned:   true,
				Service:    svc.Metadata.Name,
				AgeSeconds: int64(deletingFor.Seconds()),
			}, nil
		}
		return CleanupResponse{
			Action:     "noop",
			Reason:     "already_deleting",
			Service:    svc.Metadata.Name,
			AgeSeconds: int64(deletingFor.Seconds()),
		}, nil
	}

	age, hasAge := sessionAge(svc, now)
	if !hasAge {
		// Fail-safe: if timestamp metadata cannot be determined, avoid premature deletion.
		m.logger.Warn("service missing session timestamp; protecting against premature deletion",
			"service", svc.Metadata.Name,
			"uid", svc.Metadata.UID,
		)
		return CleanupResponse{
			Action:  "protected",
			Reason:  "missing_timestamp",
			Service: svc.Metadata.Name,
		}, nil
	}
	ageSeconds := int64(age.Seconds())

	if sts.DesiredReplicas() > 0 {
		if age < m.cfg.StartupGracePeriod {
			return CleanupResponse{
				Action:     "protected",
				Reason:     "startup_grace_period",
				Service:    svc.Metadata.Name,
				AgeSeconds: ageSeconds,
			}, nil
		}
		if sts.Status.ReadyReplicas >= 1 {
			return CleanupResponse{
				Action:     "protected",
				Reason:     "session_active",
				Service:    svc.Metadata.Name,
				AgeSeconds: ageSeconds,
			}, nil
		}
		if age < m.cfg.StartupTimeout {
			return CleanupResponse{
				Action:     "protected",
				Reason:     "startup_in_progress",
				Service:    svc.Metadata.Name,
				AgeSeconds: ageSeconds,
			}, nil
		}

		// Confirmed failed startup: scale StatefulSet down to 0 and delete the managed Service
		// using a UID precondition so a concurrent new start is never deleted.
		if err := m.kube.ScaleStatefulSet(ctx, m.cfg.KubeNamespace, m.cfg.KubeStatefulSetName, 0); err != nil {
			m.logger.Error("cleanup failed to scale down timed-out statefulset", "err", err)
			return CleanupResponse{}, ErrClusterUnavailable
		}
		if err := m.kube.DeleteService(ctx, m.cfg.KubeNamespace, svc.Metadata.Name, svc.Metadata.UID); err != nil {
			if errors.Is(err, k8s.ErrConflict) {
				return CleanupResponse{
					Action:     "protected",
					Reason:     "service_replaced_concurrently",
					Service:    svc.Metadata.Name,
					AgeSeconds: ageSeconds,
				}, nil
			}
			if !errors.Is(err, k8s.ErrNotFound) {
				m.logger.Error("cleanup failed to delete service after failed startup", "err", err)
				return CleanupResponse{}, ErrClusterUnavailable
			}
		}
		m.logger.Info("cleaned up failed startup",
			"service", svc.Metadata.Name,
			"uid", svc.Metadata.UID,
			"ageSeconds", ageSeconds,
		)
		return CleanupResponse{
			Action:     "cleaned_failed_startup",
			Reason:     "startup_timeout_exceeded",
			Service:    svc.Metadata.Name,
			AgeSeconds: ageSeconds,
		}, nil
	}

	// StatefulSet desired replicas == 0.
	// Protect very recent Services to avoid racing an in-flight POST /v1/start between
	// CreateService and ScaleStatefulSet(1).
	if age < m.cfg.StartInFlightGrace {
		return CleanupResponse{
			Action:     "protected",
			Reason:     "start_in_flight",
			Service:    svc.Metadata.Name,
			AgeSeconds: ageSeconds,
		}, nil
	}

	if err := m.kube.DeleteService(ctx, m.cfg.KubeNamespace, svc.Metadata.Name, svc.Metadata.UID); err != nil {
		if errors.Is(err, k8s.ErrNotFound) {
			return CleanupResponse{
				Action:  "noop",
				Reason:  "already_deleted",
				Service: svc.Metadata.Name,
			}, nil
		}
		if errors.Is(err, k8s.ErrConflict) {
			return CleanupResponse{
				Action:     "protected",
				Reason:     "service_replaced_concurrently",
				Service:    svc.Metadata.Name,
				AgeSeconds: ageSeconds,
			}, nil
		}
		m.logger.Error("cleanup failed to delete idle service", "err", err)
		return CleanupResponse{}, ErrClusterUnavailable
	}

	m.logger.Info("deleted idle public service",
		"service", svc.Metadata.Name,
		"uid", svc.Metadata.UID,
		"ageSeconds", ageSeconds,
	)
	return CleanupResponse{
		Action:     "deleted_idle_service",
		Reason:     "statefulset_scaled_to_zero",
		Service:    svc.Metadata.Name,
		AgeSeconds: ageSeconds,
	}, nil
}

func (m *Manager) evaluateRunningStatus(ctx context.Context, sts *k8s.StatefulSet, svc *k8s.Service) (StatusResponse, error) {
	pods, err := m.kube.ListPods(ctx, m.cfg.KubeNamespace, m.cfg.KubePodSelector)
	if err != nil {
		m.logger.Error("failed to list pods for status", "err", err)
		return StatusResponse{}, ErrClusterUnavailable
	}

	sessionID := ""
	if svc != nil {
		sessionID = svc.Metadata.Annotations[AnnotationSessionID]
	}

	now := m.now()
	startedAt, hasStartedAt := sessionStartedAt(svc, pods)
	startedAtStr := ""
	var elapsed time.Duration
	if hasStartedAt {
		startedAtStr = startedAt.UTC().Format(time.RFC3339)
		elapsed = nonNegativeDuration(now.Sub(startedAt))
	}
	pastTimeout := hasStartedAt && elapsed >= m.cfg.StartupTimeout

	base := StatusResponse{
		SessionID: sessionID,
		StartedAt: startedAtStr,
	}

	if svc == nil || svc.Metadata.DeletionTimestamp != nil {
		if pastTimeout {
			base.State = StateFailed
			base.Stage = StageStartupTimeout
			base.Message = "Public endpoint did not become ready before the startup deadline. Please wait a minute and try starting the server again."
			return base, nil
		}
		base.State = StateStarting
		base.Stage = StageAwaitingIP
		if svc != nil && svc.Metadata.DeletionTimestamp != nil {
			base.Message = "Previous public endpoint is finishing teardown; waiting for a fresh external IP."
		} else {
			base.Message = "Waiting for temporary public endpoint to be created."
		}
		return base, nil
	}

	if sts.Status.ReadyReplicas < 1 || !hasReadyPod(pods) {
		if unrecoverablePodError(pods, hasStartedAt && elapsed >= m.cfg.StartupGracePeriod) {
			base.State = StateFailed
			base.Stage = StageError
			base.Message = "Server container encountered a startup error. Please wait for cleanup and retry starting the server."
			return base, nil
		}
		if pastTimeout {
			base.State = StateFailed
			base.Stage = StageStartupTimeout
			base.Message = "Server pod did not become ready before the startup deadline. Please wait a minute and try starting the server again."
			return base, nil
		}
		base.State = StateStarting
		base.Stage = StageProvisioningPod
		base.Message = "Provisioning compute capacity and starting Minecraft server pod."
		return base, nil
	}

	host := extractExternalHost(svc)
	if host == "" {
		if pastTimeout {
			base.State = StateFailed
			base.Stage = StageStartupTimeout
			base.Message = "External IP address was not assigned before the startup deadline. Please wait a minute and try starting the server again."
			return base, nil
		}
		base.State = StateStarting
		base.Stage = StageAwaitingIP
		base.Message = "Server pod is ready; waiting for external IP address assignment."
		return base, nil
	}

	probeCtx, cancel := context.WithTimeout(ctx, m.cfg.MCProbeTimeout)
	defer cancel()

	if err := m.prober.Probe(probeCtx, host, m.cfg.MinecraftPort); err != nil {
		m.logger.Info("minecraft slp probe not ready yet", "err", err)
		if pastTimeout {
			base.State = StateFailed
			base.Stage = StageStartupTimeout
			base.Message = "Minecraft server did not accept connections before the startup deadline. Please wait a minute and try starting the server again."
			return base, nil
		}
		base.State = StateStarting
		base.Stage = StageStartingMinecraft
		base.Message = "External IP assigned; waiting for Minecraft server to accept connections."
		return base, nil
	}

	base.State = StateOnline
	base.Stage = StageReady
	base.Host = host
	base.Port = m.cfg.MinecraftPort
	base.Address = net.JoinHostPort(host, strconv.Itoa(m.cfg.MinecraftPort))
	base.Message = "Server is online and accepting Minecraft connections."
	return base, nil
}

func (m *Manager) getPublicService(ctx context.Context) (*k8s.Service, error) {
	svc, err := m.kube.GetService(ctx, m.cfg.KubeNamespace, m.cfg.KubePublicSvcName)
	if err != nil {
		if errors.Is(err, k8s.ErrNotFound) {
			return nil, nil
		}
		return nil, err
	}
	return svc, nil
}

func (m *Manager) buildPublicService(sessionID, startedAt string) *k8s.Service {
	port := int32(m.cfg.MinecraftPort)
	return &k8s.Service{
		APIVersion: "v1",
		Kind:       "Service",
		Metadata: k8s.ObjectMeta{
			Name:      m.cfg.KubePublicSvcName,
			Namespace: m.cfg.KubeNamespace,
			Labels: map[string]string{
				LabelAppName:      ValueAppName,
				LabelAppComponent: ValueAppComponent,
				LabelManagedBy:    ValueManagedBy,
			},
			Annotations: map[string]string{
				AnnotationSessionStartedAt: startedAt,
				AnnotationSessionID:        sessionID,
			},
		},
		Spec: k8s.ServiceSpec{
			Type: "LoadBalancer",
			Selector: map[string]string{
				LabelAppName: ValueAppName,
			},
			Ports: []k8s.ServicePort{
				{
					Name:       "minecraft",
					Protocol:   "TCP",
					Port:       port,
					TargetPort: port,
				},
			},
		},
	}
}

func sessionStartedAt(svc *k8s.Service, pods []k8s.Pod) (time.Time, bool) {
	if svc != nil {
		if raw := svc.Metadata.Annotations[AnnotationSessionStartedAt]; raw != "" {
			if parsed, err := time.Parse(time.RFC3339, raw); err == nil {
				return parsed, true
			}
		}
		if svc.Metadata.CreationTimestamp != nil && !svc.Metadata.CreationTimestamp.IsZero() {
			return *svc.Metadata.CreationTimestamp, true
		}
	}
	var earliest time.Time
	for _, p := range pods {
		if p.Metadata.CreationTimestamp != nil && !p.Metadata.CreationTimestamp.IsZero() {
			if earliest.IsZero() || p.Metadata.CreationTimestamp.Before(earliest) {
				earliest = *p.Metadata.CreationTimestamp
			}
		}
	}
	if !earliest.IsZero() {
		return earliest, true
	}
	return time.Time{}, false
}

func sessionAge(svc *k8s.Service, now time.Time) (time.Duration, bool) {
	ts, ok := sessionStartedAt(svc, nil)
	if !ok {
		return 0, false
	}
	return nonNegativeDuration(now.Sub(ts)), true
}

func nonNegativeDuration(d time.Duration) time.Duration {
	if d < 0 {
		return 0
	}
	return d
}

func hasReadyPod(pods []k8s.Pod) bool {
	for _, p := range pods {
		if p.Status.Phase != "Running" {
			continue
		}
		for _, cond := range p.Status.Conditions {
			if cond.Type == "Ready" && cond.Status == "True" {
				return true
			}
		}
	}
	return false
}

func unrecoverablePodError(pods []k8s.Pod, pastGrace bool) bool {
	for _, p := range pods {
		if p.Status.Phase == "Failed" {
			return true
		}
		if hasContainerError(p.Status.InitContainerStatuses, pastGrace) || hasContainerError(p.Status.ContainerStatuses, pastGrace) {
			return true
		}
	}
	return false
}

func hasContainerError(statuses []k8s.ContainerStatus, pastGrace bool) bool {
	for _, cs := range statuses {
		if cs.State.Waiting != nil {
			switch cs.State.Waiting.Reason {
			case "ImagePullBackOff", "ErrImagePull", "InvalidImageName", "CreateContainerConfigError":
				return true
			case "CrashLoopBackOff":
				if pastGrace || cs.RestartCount >= 3 {
					return true
				}
			}
		}
		if cs.State.Terminated != nil && cs.State.Terminated.ExitCode != 0 && pastGrace {
			return true
		}
	}
	return false
}

func extractExternalHost(svc *k8s.Service) string {
	if svc == nil {
		return ""
	}
	for _, ing := range svc.Status.LoadBalancer.Ingress {
		if ing.IP != "" {
			return ing.IP
		}
		if ing.Hostname != "" {
			return ing.Hostname
		}
	}
	return ""
}

func randomHex(nBytes int) (string, error) {
	buf := make([]byte, nBytes)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return hex.EncodeToString(buf), nil
}
