package status5m

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/stretchr/testify/mock"
	"github.com/stretchr/testify/require"
	corev1 "k8s.io/api/core/v1"
	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"
	"k8s.io/client-go/kubernetes/fake"

	"go.temporal.io/sdk/testsuite"
)

var sample = ClusterStatus{Nodes: []Node{{Name: "n1", Ready: true}}, NodesReady: 1, Pods: 3, PodsNotReady: 1,
	NotReady: []Pod{{Namespace: "default", Name: "demo-web", Phase: "Pending", Reason: "ImagePullBackOff"}}}

// run executes the workflow in Temporal's test environment, which skips the time a workflow spends
// waiting on a timer. It returns the result and how much workflow time had passed when each
// activity started (-1: never started).
func run(t *testing.T, req Request, collect func() (ClusterStatus, error)) (res Result, collectedAfter, deliveredAfter time.Duration, err error) {
	t.Helper()
	var suite testsuite.WorkflowTestSuite
	env := suite.NewTestWorkflowEnvironment()
	env.RegisterActivity(&Activities{})
	start := env.Now()
	collectedAfter, deliveredAfter = -1, -1
	env.OnActivity(acts.CollectStatus, mock.Anything).Return(func(context.Context) (ClusterStatus, error) {
		collectedAfter = env.Now().Sub(start)
		return collect()
	})
	env.OnActivity(acts.DeliverStatus, mock.Anything, mock.Anything).Return(func(_ context.Context, d Delivery) (Receipt, error) {
		deliveredAfter = env.Now().Sub(start)
		return Receipt{DeliveredAt: env.Now(), Path: d.WorkflowID + ".txt"}, nil
	})
	// One second before the status is due nothing may have been read yet.
	wait := req.Wait
	if wait <= 0 {
		wait = DefaultWait
	}
	early := false
	env.RegisterDelayedCallback(func() { early = collectedAfter >= 0 }, wait-time.Second)

	env.ExecuteWorkflow(StatusWorkflow, req)
	require.True(t, env.IsWorkflowCompleted())
	require.False(t, early, "the status was collected before the timer fired")
	if err = env.GetWorkflowError(); err == nil {
		require.NoError(t, env.GetWorkflowResult(&res))
	}
	return res, collectedAfter, deliveredAfter, err
}

// The test of criterion 3: it fails when the timer is removed from StatusWorkflow.
func TestStatusComesFiveMinutesAfterTheRequest(t *testing.T) {
	wall := time.Now()
	res, collectedAfter, deliveredAfter, err := run(t, Request{Note: "test"}, func() (ClusterStatus, error) { return sample, nil })
	require.NoError(t, err)
	require.GreaterOrEqual(t, collectedAfter, 5*time.Minute, "collected before five minutes of workflow time had passed")
	require.Less(t, collectedAfter, 5*time.Minute+time.Second)
	require.GreaterOrEqual(t, deliveredAfter, collectedAfter)
	require.Equal(t, 5*time.Minute, res.DueAt.Sub(res.RequestedAt))
	require.Equal(t, 5*time.Minute, res.TimerFor)
	require.Equal(t, sample, res.Status)
	require.NotEmpty(t, res.Receipt.Path)
	require.Less(t, time.Since(wall), time.Minute, "the test environment should skip the five minutes")
}

func TestWaitComesFromTheRequest(t *testing.T) {
	_, collectedAfter, _, err := run(t, Request{Wait: 90 * time.Second}, func() (ClusterStatus, error) { return sample, nil })
	require.NoError(t, err)
	require.GreaterOrEqual(t, collectedAfter, 90*time.Second)
	require.Less(t, collectedAfter, 91*time.Second)
}

func TestFailedCollectIsRetried(t *testing.T) {
	calls := 0
	res, _, deliveredAfter, err := run(t, Request{}, func() (ClusterStatus, error) {
		if calls++; calls < 3 {
			return ClusterStatus{}, errors.New("connection refused")
		}
		return sample, nil
	})
	require.NoError(t, err)
	require.Equal(t, 3, calls)
	require.Equal(t, sample, res.Status)
	require.GreaterOrEqual(t, deliveredAfter, 5*time.Minute)
}

func TestRefusedCollectIsNotRetriedAndNothingIsDelivered(t *testing.T) {
	calls := 0
	_, _, deliveredAfter, err := run(t, Request{}, func() (ClusterStatus, error) {
		calls++
		return ClusterStatus{}, kubeError("list nodes", &forbidden{})
	})
	require.Error(t, err)
	require.Contains(t, err.Error(), "AccessDenied")
	require.Equal(t, 1, calls)
	require.Equal(t, time.Duration(-1), deliveredAfter)
}

func TestStateQuery(t *testing.T) {
	var suite testsuite.WorkflowTestSuite
	env := suite.NewTestWorkflowEnvironment()
	env.RegisterActivity(&Activities{})
	env.OnActivity(acts.CollectStatus, mock.Anything).Return(sample, nil)
	env.OnActivity(acts.DeliverStatus, mock.Anything, mock.Anything).Return(Receipt{Path: "x"}, nil)
	var during State
	env.RegisterDelayedCallback(func() {
		v, err := env.QueryWorkflow(QueryState)
		require.NoError(t, err)
		require.NoError(t, v.Get(&during))
	}, 2*time.Minute)
	env.ExecuteWorkflow(StatusWorkflow, Request{})
	require.NoError(t, env.GetWorkflowError())
	require.Equal(t, "waiting", during.Phase)
	require.Equal(t, 5*time.Minute, during.DueAt.Sub(during.RequestedAt))
	v, err := env.QueryWorkflow(QueryState)
	require.NoError(t, err)
	var after State
	require.NoError(t, v.Get(&after))
	require.Equal(t, "delivered", after.Phase)
}

func TestCollectStatusReadsNodesAndPods(t *testing.T) {
	ready := []corev1.PodCondition{{Type: corev1.PodReady, Status: corev1.ConditionTrue}}
	kube := fake.NewSimpleClientset(
		&corev1.Node{ObjectMeta: metav1.ObjectMeta{Name: "b"}, Status: corev1.NodeStatus{Conditions: []corev1.NodeCondition{{Type: corev1.NodeReady, Status: corev1.ConditionTrue}}}},
		&corev1.Node{ObjectMeta: metav1.ObjectMeta{Name: "a"}, Status: corev1.NodeStatus{Conditions: []corev1.NodeCondition{{Type: corev1.NodeReady, Status: corev1.ConditionFalse}}}},
		&corev1.Pod{ObjectMeta: metav1.ObjectMeta{Namespace: "x", Name: "ok"}, Status: corev1.PodStatus{Phase: corev1.PodRunning, Conditions: ready}},
		&corev1.Pod{ObjectMeta: metav1.ObjectMeta{Namespace: "x", Name: "done"}, Status: corev1.PodStatus{Phase: corev1.PodSucceeded}},
		&corev1.Pod{ObjectMeta: metav1.ObjectMeta{Namespace: "default", Name: "demo-web"}, Status: corev1.PodStatus{Phase: corev1.PodPending,
			ContainerStatuses: []corev1.ContainerStatus{{State: corev1.ContainerState{Waiting: &corev1.ContainerStateWaiting{Reason: "ImagePullBackOff"}}}}}},
	)
	at := time.Date(2026, 12, 23, 3, 0, 0, 0, time.UTC)
	a := &Activities{Kube: kube, Now: func() time.Time { return at }}
	st, err := a.CollectStatus(context.Background())
	require.NoError(t, err)
	require.Equal(t, at, st.CollectedAt)
	require.Equal(t, []Node{{Name: "a"}, {Name: "b", Ready: true}}, st.Nodes)
	require.Equal(t, 1, st.NodesReady)
	require.Equal(t, 3, st.Pods)
	require.Equal(t, 1, st.PodsNotReady)
	require.Equal(t, []Pod{{Namespace: "default", Name: "demo-web", Phase: "Pending", Reason: "ImagePullBackOff"}}, st.NotReady)
}

func TestDeliverStatusWritesOneFileForOneWorkflow(t *testing.T) {
	dir := t.TempDir()
	at := time.Date(2026, 12, 23, 3, 5, 1, 0, time.UTC)
	a := &Activities{OutDir: dir, Now: func() time.Time { return at }}
	d := Delivery{WorkflowID: "status5m-test", RequestedAt: at.Add(-5 * time.Minute), DueAt: at, Status: sample}
	for range 2 { // a retried attempt
		r, err := a.DeliverStatus(context.Background(), d)
		require.NoError(t, err)
		require.Equal(t, filepath.Join(dir, "status5m-test.txt"), r.Path)
		require.Equal(t, at, r.DeliveredAt)
	}
	files, err := os.ReadDir(dir)
	require.NoError(t, err)
	require.Len(t, files, 1)
	text, err := os.ReadFile(filepath.Join(dir, "status5m-test.txt"))
	require.NoError(t, err)
	for _, want := range []string{"requested: 2026-12-23T03:00:01Z", "delivered: 2026-12-23T03:05:01Z", "nodes: 1 of 1 ready", "pods: 3, not ready: 1", "default/demo-web Pending ImagePullBackOff"} {
		require.True(t, strings.Contains(string(text), want), "missing %q in:\n%s", want, text)
	}
	_, err = a.DeliverStatus(context.Background(), Delivery{WorkflowID: "../escape"})
	require.Error(t, err)
}

// forbidden is an API error with reason Forbidden.
type forbidden struct{}

func (*forbidden) Error() string { return "nodes is forbidden" }
func (*forbidden) Status() metav1.Status {
	return metav1.Status{Reason: metav1.StatusReasonForbidden, Code: 403}
}
