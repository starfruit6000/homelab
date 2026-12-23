package manager

import (
	"bufio"
	"bytes"
	"context"
	"encoding/binary"
	"errors"
	"io"
	"net"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/config"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/k8s"
	"github.com/starfruit6000/homelab/services/pumpkin-manager/internal/mcprobe"
)

type fakeKubeClient struct {
	mu sync.Mutex

	sts  *k8s.StatefulSet
	pods []k8s.Pod
	svc  *k8s.Service

	getSTSErr    error
	scaleSTSErr  error
	listPodsErr  error
	getSvcErr    error
	createSvcErr error
	deleteSvcErr error
	createHook   func() // optional hook to simulate concurrent cross-instance creation

	scaleCalls      []int32
	createSvcCalls  int
	deleteSvcCalls  int
	lastDeletedUID  string
	lastCreatedSvc  *k8s.Service
	readOnlyCheckFn func(op string)
}

func newFakeKubeClient(replicas, ready int32) *fakeKubeClient {
	r := replicas
	return &fakeKubeClient{
		sts: &k8s.StatefulSet{
			Metadata: k8s.ObjectMeta{Name: "pumpkin", Namespace: "gcp-pumpkin"},
			Spec:     k8s.StatefulSetSpec{Replicas: &r},
			Status:   k8s.StatefulSetStatus{Replicas: replicas, ReadyReplicas: ready},
		},
	}
}

func (f *fakeKubeClient) GetStatefulSet(_ context.Context, _, _ string) (*k8s.StatefulSet, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.getSTSErr != nil {
		return nil, f.getSTSErr
	}
	cp := *f.sts
	if f.sts.Spec.Replicas != nil {
		r := *f.sts.Spec.Replicas
		cp.Spec.Replicas = &r
	}
	return &cp, nil
}

func (f *fakeKubeClient) ScaleStatefulSet(_ context.Context, _, _ string, replicas int32) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.readOnlyCheckFn != nil {
		f.readOnlyCheckFn("ScaleStatefulSet")
	}
	if f.scaleSTSErr != nil {
		return f.scaleSTSErr
	}
	f.scaleCalls = append(f.scaleCalls, replicas)
	r := replicas
	f.sts.Spec.Replicas = &r
	f.sts.Status.Replicas = replicas
	if replicas == 0 {
		f.sts.Status.ReadyReplicas = 0
	}
	return nil
}

func (f *fakeKubeClient) ListPods(_ context.Context, _, _ string) ([]k8s.Pod, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.listPodsErr != nil {
		return nil, f.listPodsErr
	}
	out := make([]k8s.Pod, len(f.pods))
	copy(out, f.pods)
	return out, nil
}

func (f *fakeKubeClient) GetService(_ context.Context, _, _ string) (*k8s.Service, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.getSvcErr != nil {
		return nil, f.getSvcErr
	}
	if f.svc == nil {
		return nil, k8s.ErrNotFound
	}
	cp := cloneService(f.svc)
	return cp, nil
}

func (f *fakeKubeClient) CreateService(_ context.Context, _ string, svc *k8s.Service) (*k8s.Service, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.readOnlyCheckFn != nil {
		f.readOnlyCheckFn("CreateService")
	}
	if f.createHook != nil {
		f.createHook()
	}
	if f.createSvcErr != nil {
		return nil, f.createSvcErr
	}
	if f.svc != nil {
		return nil, k8s.ErrAlreadyExists
	}
	f.createSvcCalls++
	cp := cloneService(svc)
	cp.Metadata.UID = "uid-generated-1"
	f.svc = cp
	f.lastCreatedSvc = cloneService(cp)
	return cloneService(cp), nil
}

func (f *fakeKubeClient) DeleteService(_ context.Context, _, _, uid string) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.readOnlyCheckFn != nil {
		f.readOnlyCheckFn("DeleteService")
	}
	if f.deleteSvcErr != nil {
		return f.deleteSvcErr
	}
	if f.svc == nil {
		return k8s.ErrNotFound
	}
	if uid != "" && f.svc.Metadata.UID != "" && f.svc.Metadata.UID != uid {
		return k8s.ErrConflict
	}
	f.deleteSvcCalls++
	f.lastDeletedUID = uid
	f.svc = nil
	return nil
}

func cloneService(in *k8s.Service) *k8s.Service {
	cp := *in
	if in.Metadata.Labels != nil {
		cp.Metadata.Labels = make(map[string]string, len(in.Metadata.Labels))
		for k, v := range in.Metadata.Labels {
			cp.Metadata.Labels[k] = v
		}
	}
	if in.Metadata.Annotations != nil {
		cp.Metadata.Annotations = make(map[string]string, len(in.Metadata.Annotations))
		for k, v := range in.Metadata.Annotations {
			cp.Metadata.Annotations[k] = v
		}
	}
	if in.Metadata.CreationTimestamp != nil {
		ts := *in.Metadata.CreationTimestamp
		cp.Metadata.CreationTimestamp = &ts
	}
	if in.Metadata.DeletionTimestamp != nil {
		ts := *in.Metadata.DeletionTimestamp
		cp.Metadata.DeletionTimestamp = &ts
	}
	return &cp
}

type fakeProber struct {
	err error
}

func (p fakeProber) Probe(context.Context, string, int) error {
	return p.err
}

func baseConfig() config.Config {
	return config.Config{
		KubeAPIURL:              "https://gke.example.internal",
		KubeNamespace:           "gcp-pumpkin",
		KubeStatefulSetName:     "pumpkin",
		KubePodSelector:         "app.kubernetes.io/name=pumpkin",
		KubePublicSvcName:       "pumpkin-public",
		MinecraftPort:           25565,
		StartupTimeout:          10 * time.Minute,
		StartupGracePeriod:      5 * time.Minute,
		StartInFlightGrace:      30 * time.Second,
		OrphanDeletionThreshold: 5 * time.Minute,
		MCProbeTimeout:          2 * time.Second,
		StartRateLimitPerMinute: 6,
	}
}

func managedService(uid string, startedAt time.Time, ip string) *k8s.Service {
	ts := startedAt
	svc := &k8s.Service{
		APIVersion: "v1",
		Kind:       "Service",
		Metadata: k8s.ObjectMeta{
			Name:      "pumpkin-public",
			Namespace: "gcp-pumpkin",
			UID:       uid,
			Labels: map[string]string{
				LabelAppName:      ValueAppName,
				LabelAppComponent: ValueAppComponent,
				LabelManagedBy:    ValueManagedBy,
			},
			Annotations: map[string]string{
				AnnotationSessionStartedAt: startedAt.UTC().Format(time.RFC3339),
				AnnotationSessionID:        "sess-123",
			},
			CreationTimestamp: &ts,
		},
	}
	if ip != "" {
		svc.Status.LoadBalancer.Ingress = []k8s.LoadBalancerIngress{{IP: ip}}
	}
	return svc
}

func readyPod(createdAt time.Time) k8s.Pod {
	ts := createdAt
	return k8s.Pod{
		Metadata: k8s.ObjectMeta{Name: "pumpkin-0", CreationTimestamp: &ts},
		Status: k8s.PodStatus{
			Phase:      "Running",
			Conditions: []k8s.PodCondition{{Type: "Ready", Status: "True"}},
		},
	}
}

func startLocalMinecraftSLPServer(t *testing.T) (string, int) {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen tcp: %v", err)
	}
	t.Cleanup(func() { _ = ln.Close() })

	go func() {
		for {
			conn, err := ln.Accept()
			if err != nil {
				return
			}
			go func(c net.Conn) {
				defer c.Close()
				r := bufio.NewReader(c)
				if err := consumeSLPRequest(r); err != nil {
					return
				}
				payload := `{"version":{"name":"1.21.4","protocol":769},"players":{"max":10,"online":1},"description":{"text":"Pumpkin"}}`
				var body bytes.Buffer
				writeTestVarInt(&body, 0x00)
				writeTestVarInt(&body, len(payload))
				body.WriteString(payload)
				var frame bytes.Buffer
				writeTestVarInt(&frame, body.Len())
				frame.Write(body.Bytes())
				_, _ = c.Write(frame.Bytes())
			}(conn)
		}
	}()

	host, portStr, _ := net.SplitHostPort(ln.Addr().String())
	port, _ := strconv.Atoi(portStr)
	return host, port
}

func consumeSLPRequest(r *bufio.Reader) error {
	hsLen, err := readTestVarInt(r)
	if err != nil {
		return err
	}
	buf := make([]byte, hsLen)
	if _, err := io.ReadFull(r, buf); err != nil {
		return err
	}
	// Verify port field parses cleanly as part of handshake.
	pr := bytes.NewReader(buf)
	if _, err := readTestVarInt(pr); err != nil {
		return err
	}
	if _, err := readTestVarInt(pr); err != nil {
		return err
	}
	addrLen, err := readTestVarInt(pr)
	if err != nil {
		return err
	}
	if _, err := io.CopyN(io.Discard, pr, int64(addrLen)); err != nil {
		return err
	}
	var p uint16
	if err := binary.Read(pr, binary.BigEndian, &p); err != nil {
		return err
	}
	if _, err := readTestVarInt(pr); err != nil {
		return err
	}
	// Status request packet.
	reqLen, err := readTestVarInt(r)
	if err != nil || reqLen != 1 {
		return io.ErrUnexpectedEOF
	}
	_, err = readTestVarInt(r)
	return err
}

func writeTestVarInt(buf *bytes.Buffer, v int) {
	u := uint32(v)
	for {
		b := byte(u & 0x7F)
		u >>= 7
		if u != 0 {
			b |= 0x80
		}
		buf.WriteByte(b)
		if u == 0 {
			return
		}
	}
}

func readTestVarInt(r io.ByteReader) (int, error) {
	var n uint
	var res uint32
	for {
		b, err := r.ReadByte()
		if err != nil {
			return 0, err
		}
		res |= uint32(b&0x7F) << (7 * n)
		n++
		if (b & 0x80) == 0 {
			return int(int32(res)), nil
		}
	}
}

func TestStatusOfflineAndReadOnly(t *testing.T) {
	now := time.Date(2026, 12, 23, 19, 0, 0, 0, time.UTC)
	kube := newFakeKubeClient(0, 0)
	// Even with a lingering Service carrying an old IP, offline must never leak it.
	kube.svc = managedService("uid-stale", now.Add(-1*time.Hour), "203.0.113.99")
	kube.readOnlyCheckFn = func(op string) {
		t.Fatalf("GET /v1/status must be strictly read-only, but called %s", op)
	}

	mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

	for i := 0; i < 5; i++ {
		st, err := mgr.Status(context.Background())
		if err != nil {
			t.Fatalf("Status failed: %v", err)
		}
		if st.State != StateOffline || st.Stage != StageStopped {
			t.Fatalf("got state=%q stage=%q, want offline/stopped", st.State, st.Stage)
		}
		if st.Address != "" || st.Host != "" || st.Port != 0 {
			t.Fatalf("offline response must not include stale address: %+v", st)
		}
	}
}

func TestStatusStatesAndRealMinecraftSLP(t *testing.T) {
	now := time.Date(2026, 12, 23, 19, 0, 0, 0, time.UTC)
	started := now.Add(-2 * time.Minute)

	t.Run("pending pod", func(t *testing.T) {
		kube := newFakeKubeClient(1, 0)
		kube.svc = managedService("uid-1", started, "")
		kube.pods = []k8s.Pod{{Metadata: k8s.ObjectMeta{Name: "pumpkin-0"}, Status: k8s.PodStatus{Phase: "Pending"}}}
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		st, err := mgr.Status(context.Background())
		if err != nil {
			t.Fatalf("Status: %v", err)
		}
		if st.State != StateStarting || st.Stage != StageProvisioningPod || st.Address != "" {
			t.Fatalf("unexpected status: %+v", st)
		}
	})

	t.Run("pending IP allocation", func(t *testing.T) {
		kube := newFakeKubeClient(1, 1)
		kube.svc = managedService("uid-1", started, "")
		kube.pods = []k8s.Pod{readyPod(started)}
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		st, err := mgr.Status(context.Background())
		if err != nil {
			t.Fatalf("Status: %v", err)
		}
		if st.State != StateStarting || st.Stage != StageAwaitingIP || st.Address != "" {
			t.Fatalf("unexpected status: %+v", st)
		}
	})

	t.Run("unhealthy minecraft server", func(t *testing.T) {
		kube := newFakeKubeClient(1, 1)
		kube.svc = managedService("uid-1", started, "203.0.113.10")
		kube.pods = []k8s.Pod{readyPod(started)}
		mgr := New(baseConfig(), kube, fakeProber{err: errors.New("connection refused")}, Options{Now: func() time.Time { return now }})

		st, err := mgr.Status(context.Background())
		if err != nil {
			t.Fatalf("Status: %v", err)
		}
		if st.State != StateStarting || st.Stage != StageStartingMinecraft || st.Address != "" || st.Host != "" || st.Port != 0 {
			t.Fatalf("unexpected status while minecraft not ready: %+v", st)
		}
	})

	t.Run("online with real TCP SLP probe", func(t *testing.T) {
		host, port := startLocalMinecraftSLPServer(t)
		cfg := baseConfig()
		cfg.MinecraftPort = port

		kube := newFakeKubeClient(1, 1)
		kube.svc = managedService("uid-1", started, host)
		kube.pods = []k8s.Pod{readyPod(started)}

		mgr := New(cfg, kube, mcprobe.NewTCPProber(2*time.Second), Options{Now: func() time.Time { return now }})
		st, err := mgr.Status(context.Background())
		if err != nil {
			t.Fatalf("Status: %v", err)
		}
		wantAddr := net.JoinHostPort(host, strconv.Itoa(port))
		if st.State != StateOnline || st.Stage != StageReady || st.Host != host || st.Port != port || st.Address != wantAddr {
			t.Fatalf("unexpected online status: %+v", st)
		}
	})

	t.Run("teardown deletionTimestamp hides stale IP", func(t *testing.T) {
		kube := newFakeKubeClient(1, 1)
		svc := managedService("uid-1", started, "203.0.113.10")
		del := now.Add(-10 * time.Second)
		svc.Metadata.DeletionTimestamp = &del
		kube.svc = svc
		kube.pods = []k8s.Pod{readyPod(started)}

		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})
		st, err := mgr.Status(context.Background())
		if err != nil {
			t.Fatalf("Status: %v", err)
		}
		if st.State != StateStarting || st.Stage != StageAwaitingIP || st.Address != "" || st.Host != "" {
			t.Fatalf("teardown must not expose stale address: %+v", st)
		}
	})

	t.Run("startup timeout failed without stale address", func(t *testing.T) {
		kube := newFakeKubeClient(1, 1)
		kube.svc = managedService("uid-1", now.Add(-11*time.Minute), "203.0.113.10")
		kube.pods = []k8s.Pod{readyPod(now.Add(-11 * time.Minute))}

		mgr := New(baseConfig(), kube, fakeProber{err: errors.New("timeout")}, Options{Now: func() time.Time { return now }})
		st, err := mgr.Status(context.Background())
		if err != nil {
			t.Fatalf("Status: %v", err)
		}
		if st.State != StateFailed || st.Stage != StageStartupTimeout || st.Address != "" || st.Host != "" || st.Port != 0 {
			t.Fatalf("unexpected failed timeout status: %+v", st)
		}
		if !strings.Contains(strings.ToLower(st.Message), "try starting") {
			t.Fatalf("expected retry guidance in message, got %q", st.Message)
		}
	})

	t.Run("unrecoverable ImagePullBackOff fails with safe diagnostic", func(t *testing.T) {
		kube := newFakeKubeClient(1, 0)
		kube.svc = managedService("uid-1", started, "")
		kube.pods = []k8s.Pod{{
			Metadata: k8s.ObjectMeta{Name: "pumpkin-0"},
			Status: k8s.PodStatus{
				Phase: "Pending",
				ContainerStatuses: []k8s.ContainerStatus{{
					Name: "pumpkin",
					State: k8s.ContainerState{
						Waiting: &k8s.ContainerStateWaiting{
							Reason:  "ImagePullBackOff",
							Message: "secret-internal-registry.internal/image:latest failed",
						},
					},
				}},
			},
		}}
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})
		st, err := mgr.Status(context.Background())
		if err != nil {
			t.Fatalf("Status: %v", err)
		}
		if st.State != StateFailed || st.Stage != StageError || st.Address != "" {
			t.Fatalf("unexpected pod error status: %+v", st)
		}
		if strings.Contains(st.Message, "secret-internal-registry") {
			t.Fatalf("internal container error leaked in status message: %q", st.Message)
		}
	})
}

func TestStartIdempotencyAndConcurrency(t *testing.T) {
	now := time.Date(2026, 12, 23, 19, 0, 0, 0, time.UTC)
	kube := newFakeKubeClient(0, 0)
	mgr := New(baseConfig(), kube, fakeProber{err: errors.New("not ready yet")}, Options{
		Now:     func() time.Time { return now },
		RandHex: func(int) (string, error) { return "deadbeef01", nil },
	})

	// Launch 10 concurrent start calls from offline state.
	const workers = 10
	var wg sync.WaitGroup
	codes := make([]int, workers)
	statuses := make([]StatusResponse, workers)
	errs := make([]error, workers)

	for i := 0; i < workers; i++ {
		wg.Add(1)
		go func(idx int) {
			defer wg.Done()
			codes[idx], statuses[idx], errs[idx] = mgr.Start(context.Background())
		}(i)
	}
	wg.Wait()

	for i := 0; i < workers; i++ {
		if errs[i] != nil {
			t.Fatalf("worker %d error: %v", i, errs[i])
		}
		if codes[i] != http.StatusAccepted {
			t.Fatalf("worker %d code = %d, want 202", i, codes[i])
		}
		if statuses[i].SessionID != "deadbeef01" || statuses[i].StartedAt != now.Format(time.RFC3339) {
			t.Fatalf("worker %d unexpected status: %+v", i, statuses[i])
		}
	}

	if kube.createSvcCalls != 1 {
		t.Fatalf("CreateService called %d times, want 1", kube.createSvcCalls)
	}
	if len(kube.scaleCalls) != 1 || kube.scaleCalls[0] != 1 {
		t.Fatalf("ScaleStatefulSet calls = %v, want [1]", kube.scaleCalls)
	}

	// Verify deterministic Service spec.
	svc := kube.lastCreatedSvc
	if svc == nil || svc.Metadata.Name != "pumpkin-public" || svc.Spec.Type != "LoadBalancer" {
		t.Fatalf("unexpected created Service: %+v", svc)
	}
	if svc.Metadata.Labels[LabelManagedBy] != ValueManagedBy ||
		svc.Metadata.Labels[LabelAppName] != ValueAppName ||
		svc.Metadata.Labels[LabelAppComponent] != ValueAppComponent {
		t.Fatalf("unexpected Service labels: %+v", svc.Metadata.Labels)
	}
	if svc.Spec.Selector[LabelAppName] != ValueAppName || len(svc.Spec.Ports) != 1 ||
		svc.Spec.Ports[0].Port != 25565 || svc.Spec.Ports[0].TargetPort != 25565 || svc.Spec.Ports[0].Protocol != "TCP" {
		t.Fatalf("unexpected Service spec: %+v", svc.Spec)
	}

	// Advance clock by 2 minutes and call Start again: must NOT reset started-at!
	now = now.Add(2 * time.Minute)
	code, st, err := mgr.Start(context.Background())
	if err != nil || code != http.StatusAccepted {
		t.Fatalf("repeated Start = (%d, %+v, %v), want 202", code, st, err)
	}
	if st.StartedAt != "2026-12-23T19:00:00Z" {
		t.Fatalf("repeated Start reset startedAt to %q", st.StartedAt)
	}

	// Once online, Start returns 200 OK without modifying anything.
	kube.sts.Status.ReadyReplicas = 1
	kube.pods = []k8s.Pod{readyPod(now)}
	kube.svc.Status.LoadBalancer.Ingress = []k8s.LoadBalancerIngress{{IP: "203.0.113.10"}}
	mgr.prober = fakeProber{err: nil}

	code, st, err = mgr.Start(context.Background())
	if err != nil || code != http.StatusOK || st.State != StateOnline || st.Address != "203.0.113.10:25565" {
		t.Fatalf("online Start = (%d, %+v, %v), want 200 online", code, st, err)
	}
}

func TestStartHandlesServiceAlreadyExistsAndTeardown(t *testing.T) {
	now := time.Date(2026, 12, 23, 19, 0, 0, 0, time.UTC)

	t.Run("cross-instance 409 AlreadyExists re-fetches service", func(t *testing.T) {
		kube := newFakeKubeClient(0, 0)
		kube.createHook = func() {
			// Simulate another Cloud Run instance creating the Service just before our POST landed.
			kube.svc = managedService("uid-peer", now, "")
			kube.svc.Metadata.Annotations[AnnotationSessionID] = "peer-session"
		}
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})
		code, st, err := mgr.Start(context.Background())
		if err != nil || code != http.StatusAccepted || st.SessionID != "peer-session" {
			t.Fatalf("Start after 409 = (%d, %+v, %v)", code, st, err)
		}
		if len(kube.scaleCalls) != 1 || kube.scaleCalls[0] != 1 {
			t.Fatalf("expected ScaleStatefulSet(1), got %v", kube.scaleCalls)
		}
	})

	t.Run("rejects start while service is deleting", func(t *testing.T) {
		kube := newFakeKubeClient(0, 0)
		svc := managedService("uid-del", now.Add(-1*time.Minute), "")
		del := now
		svc.Metadata.DeletionTimestamp = &del
		kube.svc = svc

		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})
		_, _, err := mgr.Start(context.Background())
		if !errors.Is(err, ErrEndpointTearingDown) {
			t.Fatalf("err = %v, want ErrEndpointTearingDown", err)
		}
	})
}

func TestCleanupScenarios(t *testing.T) {
	now := time.Date(2026, 12, 23, 20, 0, 0, 0, time.UTC)

	t.Run("deletes idle service and second run is noop", func(t *testing.T) {
		kube := newFakeKubeClient(0, 0)
		kube.svc = managedService("uid-idle", now.Add(-2*time.Minute), "203.0.113.10")
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		res, err := mgr.Cleanup(context.Background())
		if err != nil || res.Action != "deleted_idle_service" || kube.deleteSvcCalls != 1 || kube.lastDeletedUID != "uid-idle" {
			t.Fatalf("first cleanup = (%+v, %v), deletes=%d uid=%q", res, err, kube.deleteSvcCalls, kube.lastDeletedUID)
		}

		res2, err := mgr.Cleanup(context.Background())
		if err != nil || res2.Action != "noop" || res2.Reason != "no_service" {
			t.Fatalf("second cleanup = (%+v, %v), want noop/no_service", res2, err)
		}
	})

	t.Run("protects startup grace period", func(t *testing.T) {
		kube := newFakeKubeClient(1, 0)
		kube.svc = managedService("uid-grace", now.Add(-2*time.Minute), "")
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		res, err := mgr.Cleanup(context.Background())
		if err != nil || res.Action != "protected" || res.Reason != "startup_grace_period" || kube.deleteSvcCalls != 0 {
			t.Fatalf("got (%+v, %v), deletes=%d", res, err, kube.deleteSvcCalls)
		}
	})

	t.Run("protects active ready session", func(t *testing.T) {
		kube := newFakeKubeClient(1, 1)
		kube.svc = managedService("uid-active", now.Add(-3*time.Hour), "203.0.113.10")
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		res, err := mgr.Cleanup(context.Background())
		if err != nil || res.Action != "protected" || res.Reason != "session_active" || kube.deleteSvcCalls != 0 {
			t.Fatalf("got (%+v, %v), deletes=%d", res, err, kube.deleteSvcCalls)
		}
	})

	t.Run("protects startup in progress between grace and timeout", func(t *testing.T) {
		kube := newFakeKubeClient(1, 0)
		kube.svc = managedService("uid-starting", now.Add(-7*time.Minute), "")
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		res, err := mgr.Cleanup(context.Background())
		if err != nil || res.Action != "protected" || res.Reason != "startup_in_progress" || kube.deleteSvcCalls != 0 {
			t.Fatalf("got (%+v, %v), deletes=%d", res, err, kube.deleteSvcCalls)
		}
	})

	t.Run("cleans failed startup past timeout", func(t *testing.T) {
		kube := newFakeKubeClient(1, 0)
		kube.svc = managedService("uid-failed", now.Add(-12*time.Minute), "")
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		res, err := mgr.Cleanup(context.Background())
		if err != nil || res.Action != "cleaned_failed_startup" {
			t.Fatalf("got (%+v, %v), want cleaned_failed_startup", res, err)
		}
		if len(kube.scaleCalls) != 1 || kube.scaleCalls[0] != 0 {
			t.Fatalf("expected scale to 0, got %v", kube.scaleCalls)
		}
		if kube.deleteSvcCalls != 1 || kube.lastDeletedUID != "uid-failed" {
			t.Fatalf("expected service deleted with uid-failed, deletes=%d uid=%q", kube.deleteSvcCalls, kube.lastDeletedUID)
		}
	})

	t.Run("transient k8s api error does not delete service", func(t *testing.T) {
		kube := newFakeKubeClient(0, 0)
		kube.svc = managedService("uid-keep", now.Add(-1*time.Hour), "203.0.113.10")
		kube.getSTSErr = errors.New("apiserver timeout")
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		_, err := mgr.Cleanup(context.Background())
		if !errors.Is(err, ErrClusterUnavailable) {
			t.Fatalf("err = %v, want ErrClusterUnavailable", err)
		}
		if kube.deleteSvcCalls != 0 || kube.svc == nil {
			t.Fatalf("transient error must never delete service")
		}
	})

	t.Run("protects start_in_flight race under 30s", func(t *testing.T) {
		kube := newFakeKubeClient(0, 0)
		kube.svc = managedService("uid-fresh", now.Add(-10*time.Second), "")
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		res, err := mgr.Cleanup(context.Background())
		if err != nil || res.Action != "protected" || res.Reason != "start_in_flight" || kube.deleteSvcCalls != 0 {
			t.Fatalf("got (%+v, %v), deletes=%d", res, err, kube.deleteSvcCalls)
		}
	})

	t.Run("uid precondition conflict protects concurrently replaced service", func(t *testing.T) {
		kube := newFakeKubeClient(0, 0)
		kube.svc = managedService("uid-old", now.Add(-5*time.Minute), "")
		kube.deleteSvcErr = k8s.ErrConflict
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		res, err := mgr.Cleanup(context.Background())
		if err != nil || res.Action != "protected" || res.Reason != "service_replaced_concurrently" {
			t.Fatalf("got (%+v, %v), want protected/service_replaced_concurrently", res, err)
		}
	})

	t.Run("stuck deletionTimestamp triggers orphan_warning", func(t *testing.T) {
		kube := newFakeKubeClient(0, 0)
		svc := managedService("uid-stuck", now.Add(-20*time.Minute), "")
		del := now.Add(-6 * time.Minute)
		svc.Metadata.DeletionTimestamp = &del
		kube.svc = svc
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		res, err := mgr.Cleanup(context.Background())
		if err != nil || res.Action != "orphan_warning" || !res.Orphaned || kube.deleteSvcCalls != 0 {
			t.Fatalf("got (%+v, %v), want orphan_warning orphaned=true", res, err)
		}
	})

	t.Run("recent deletionTimestamp returns already_deleting noop", func(t *testing.T) {
		kube := newFakeKubeClient(0, 0)
		svc := managedService("uid-del", now.Add(-20*time.Minute), "")
		del := now.Add(-1 * time.Minute)
		svc.Metadata.DeletionTimestamp = &del
		kube.svc = svc
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		res, err := mgr.Cleanup(context.Background())
		if err != nil || res.Action != "noop" || res.Reason != "already_deleting" || res.Orphaned {
			t.Fatalf("got (%+v, %v), want noop/already_deleting", res, err)
		}
	})

	t.Run("never deletes unmanaged service", func(t *testing.T) {
		kube := newFakeKubeClient(0, 0)
		kube.svc = &k8s.Service{
			Metadata: k8s.ObjectMeta{
				Name:   "pumpkin-public",
				UID:    "uid-foreign",
				Labels: map[string]string{LabelManagedBy: "flux"},
			},
		}
		mgr := New(baseConfig(), kube, fakeProber{}, Options{Now: func() time.Time { return now }})

		res, err := mgr.Cleanup(context.Background())
		if err != nil || res.Action != "protected" || res.Reason != "unmanaged_service" || kube.deleteSvcCalls != 0 || kube.svc == nil {
			t.Fatalf("unmanaged service must never be deleted: got (%+v, %v), deletes=%d", res, err, kube.deleteSvcCalls)
		}
	})
}
