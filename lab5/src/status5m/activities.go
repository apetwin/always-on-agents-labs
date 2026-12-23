package status5m

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	corev1 "k8s.io/api/core/v1"
	apierrors "k8s.io/apimachinery/pkg/api/errors"
	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"
	"k8s.io/client-go/kubernetes"

	"go.temporal.io/sdk/temporal"
)

// maxListed bounds how many pods one status names; the count is always complete.
const maxListed = 25

// Node is one node of the cluster.
type Node struct {
	Name    string
	Ready   bool
	Version string
}

// Pod is one pod that is not ready.
type Pod struct {
	Namespace string
	Name      string
	Phase     string
	Reason    string `json:",omitempty"`
}

// ClusterStatus is what CollectStatus reads.
type ClusterStatus struct {
	CollectedAt  time.Time
	Nodes        []Node
	NodesReady   int
	Pods         int   // all pods
	PodsNotReady int   // pods that are neither ready nor finished
	NotReady     []Pod // at most maxListed of them
}

// Delivery is the input of DeliverStatus.
type Delivery struct {
	WorkflowID  string
	Note        string
	RequestedAt time.Time
	DueAt       time.Time
	Status      ClusterStatus
}

// Receipt says where and when a status was delivered.
type Receipt struct {
	DeliveredAt time.Time
	Path        string
}

// Activities holds what the side effects need. Kube is used for get and list calls only.
type Activities struct {
	Kube   kubernetes.Interface
	OutDir string           // where DeliverStatus writes
	Now    func() time.Time // nil: time.Now
}

func (a *Activities) now() time.Time {
	if a.Now != nil {
		return a.Now().UTC()
	}
	return time.Now().UTC()
}

// CollectStatus lists the nodes and the pods of all namespaces.
func (a *Activities) CollectStatus(ctx context.Context) (ClusterStatus, error) {
	st := ClusterStatus{CollectedAt: a.now()}
	nodes, err := a.Kube.CoreV1().Nodes().List(ctx, metav1.ListOptions{})
	if err != nil {
		return st, kubeError("list nodes", err)
	}
	for _, n := range nodes.Items {
		node := Node{Name: n.Name, Version: n.Status.NodeInfo.KubeletVersion}
		for _, c := range n.Status.Conditions {
			if c.Type == corev1.NodeReady && c.Status == corev1.ConditionTrue {
				node.Ready = true
			}
		}
		if node.Ready {
			st.NodesReady++
		}
		st.Nodes = append(st.Nodes, node)
	}
	sort.Slice(st.Nodes, func(i, j int) bool { return st.Nodes[i].Name < st.Nodes[j].Name })

	pods, err := a.Kube.CoreV1().Pods(metav1.NamespaceAll).List(ctx, metav1.ListOptions{})
	if err != nil {
		return st, kubeError("list pods", err)
	}
	st.Pods = len(pods.Items)
	for _, p := range pods.Items {
		if podReady(p) || p.Status.Phase == corev1.PodSucceeded {
			continue
		}
		st.PodsNotReady++
		st.NotReady = append(st.NotReady, Pod{Namespace: p.Namespace, Name: p.Name, Phase: string(p.Status.Phase), Reason: podReason(p)})
	}
	sort.Slice(st.NotReady, func(i, j int) bool {
		x, y := st.NotReady[i], st.NotReady[j]
		return x.Namespace+"/"+x.Name < y.Namespace+"/"+y.Name
	})
	if len(st.NotReady) > maxListed {
		st.NotReady = st.NotReady[:maxListed]
	}
	return st, nil
}

// kubeError marks a refusal as not worth another attempt: the rights will not change by waiting.
func kubeError(what string, err error) error {
	if apierrors.IsForbidden(err) || apierrors.IsUnauthorized(err) {
		return temporal.NewNonRetryableApplicationError(what+": "+err.Error(), "AccessDenied", err)
	}
	return fmt.Errorf("%s: %w", what, err)
}

func podReady(p corev1.Pod) bool {
	for _, c := range p.Status.Conditions {
		if c.Type == corev1.PodReady {
			return c.Status == corev1.ConditionTrue
		}
	}
	return false
}

// podReason is the first reason a container gives for waiting or having ended.
func podReason(p corev1.Pod) string {
	for _, list := range [][]corev1.ContainerStatus{p.Status.InitContainerStatuses, p.Status.ContainerStatuses} {
		for _, c := range list {
			if c.State.Waiting != nil && c.State.Waiting.Reason != "" {
				return c.State.Waiting.Reason
			}
			if c.State.Terminated != nil && c.State.Terminated.ExitCode != 0 {
				return c.State.Terminated.Reason
			}
		}
	}
	return p.Status.Reason
}

// Text is the status as a person reads it.
func (d Delivery) Text(deliveredAt time.Time) string {
	var b strings.Builder
	st := d.Status
	fmt.Fprintf(&b, "Cluster status (workflow %s)\n", d.WorkflowID)
	if d.Note != "" {
		fmt.Fprintf(&b, "note:      %s\n", d.Note)
	}
	fmt.Fprintf(&b, "requested: %s\n", d.RequestedAt.UTC().Format(time.RFC3339))
	fmt.Fprintf(&b, "due:       %s\n", d.DueAt.UTC().Format(time.RFC3339))
	fmt.Fprintf(&b, "collected: %s\n", st.CollectedAt.UTC().Format(time.RFC3339))
	fmt.Fprintf(&b, "delivered: %s\n", deliveredAt.UTC().Format(time.RFC3339))
	fmt.Fprintf(&b, "nodes: %d of %d ready\n", st.NodesReady, len(st.Nodes))
	for _, n := range st.Nodes {
		state := "Ready"
		if !n.Ready {
			state = "NotReady"
		}
		fmt.Fprintf(&b, "  %s %s %s\n", n.Name, state, n.Version)
	}
	fmt.Fprintf(&b, "pods: %d, not ready: %d\n", st.Pods, st.PodsNotReady)
	for _, p := range st.NotReady {
		fmt.Fprintf(&b, "  %s/%s %s %s\n", p.Namespace, p.Name, p.Phase, p.Reason)
	}
	if st.PodsNotReady > len(st.NotReady) {
		fmt.Fprintf(&b, "  (%d more not listed)\n", st.PodsNotReady-len(st.NotReady))
	}
	return b.String()
}

// DeliverStatus writes the status to OutDir/<workflow id>.txt. The file name comes from the
// workflow id and the file is replaced as a whole, so a retried attempt leaves one status, not two.
func (a *Activities) DeliverStatus(ctx context.Context, d Delivery) (Receipt, error) {
	if strings.ContainsAny(d.WorkflowID, "/\\") || d.WorkflowID == "" || strings.HasPrefix(d.WorkflowID, ".") {
		return Receipt{}, temporal.NewNonRetryableApplicationError("workflow id cannot be a file name: "+d.WorkflowID, "BadID", nil)
	}
	if err := os.MkdirAll(a.OutDir, 0o755); err != nil {
		return Receipt{}, err
	}
	r := Receipt{DeliveredAt: a.now(), Path: filepath.Join(a.OutDir, d.WorkflowID+".txt")}
	tmp, err := os.CreateTemp(a.OutDir, ".tmp-"+d.WorkflowID+"-*")
	if err != nil {
		return Receipt{}, err
	}
	defer os.Remove(tmp.Name())
	if _, err := tmp.WriteString(d.Text(r.DeliveredAt)); err != nil {
		tmp.Close()
		return Receipt{}, err
	}
	if err := tmp.Close(); err != nil {
		return Receipt{}, err
	}
	if err := os.Rename(tmp.Name(), r.Path); err != nil {
		return Receipt{}, err
	}
	return r, nil
}
