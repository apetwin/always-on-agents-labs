// Command status5m is the worker and the client of lab 5, item L5.2.
//
//	status5m worker  [-address A] [-namespace N] [-kubeconfig F] [-as USER] [-out DIR]
//	status5m start   [-address A] [-namespace N] [-wait 5m] [-id ID] [-note TEXT]
//	status5m result  [-address A] [-namespace N] -id ID      wait for the run and print its result
//	status5m state   [-address A] [-namespace N] -id ID      ask the running workflow where it is
//	status5m events  [-address A] [-namespace N] -id ID      the history: one line per event, then the times
//	status5m replay  [-address A] [-namespace N] -id ID      replay the recorded history on this code
//
// The address is a Temporal frontend, for the lab a port-forward to svc/temporal.
package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"log"
	"os"
	"time"

	enumspb "go.temporal.io/api/enums/v1"
	"go.temporal.io/sdk/client"
	"go.temporal.io/sdk/worker"
	"go.temporal.io/sdk/workflow"
	"k8s.io/client-go/kubernetes"
	"k8s.io/client-go/rest"
	"k8s.io/client-go/tools/clientcmd"

	"status5m"
)

func main() {
	if len(os.Args) < 2 {
		usage()
	}
	fs := flag.NewFlagSet(os.Args[1], flag.ExitOnError)
	address := fs.String("address", "127.0.0.1:17233", "Temporal frontend host:port")
	namespace := fs.String("namespace", "default", "Temporal namespace")
	kubeconfig := fs.String("kubeconfig", os.Getenv("KUBECONFIG"), "worker: kubeconfig file (default $KUBECONFIG)")
	as := fs.String("as", "", "worker: user to impersonate for every Kubernetes call, for example system:serviceaccount:lab5:status5m")
	out := fs.String("out", "status-out", "worker: directory the statuses are written to")
	wait := fs.Duration("wait", status5m.DefaultWait, "start: time until the status")
	id := fs.String("id", "", "workflow id (start: default status5m-<UTC time>)")
	note := fs.String("note", "", "start: free text kept with the request")
	_ = fs.Parse(os.Args[2:])

	var err error
	switch os.Args[1] {
	case "worker":
		err = runWorker(*address, *namespace, *kubeconfig, *as, *out)
	case "start":
		err = start(*address, *namespace, *id, *note, *wait)
	case "result":
		err = result(*address, *namespace, *id)
	case "state":
		err = state(*address, *namespace, *id)
	case "events":
		err = events(*address, *namespace, *id)
	case "replay":
		err = replay(*address, *namespace, *id)
	default:
		usage()
	}
	if err != nil {
		log.Fatalf("%s: %v", os.Args[1], err)
	}
}

func usage() {
	fmt.Fprintln(os.Stderr, "usage: status5m worker|start|result|state|events|replay [flags]; -h after the command lists the flags")
	os.Exit(2)
}

// dial connects to Temporal. The identity is what the history records for each step; the default
// would hold the host name, so it is set to the role and the process id only.
func dial(address, namespace string) (client.Client, error) {
	return client.Dial(client.Options{HostPort: address, Namespace: namespace, Identity: fmt.Sprintf("status5m-%s-pid-%d", os.Args[1], os.Getpid())})
}

func stamp() string { return time.Now().UTC().Format(time.RFC3339) }

func runWorker(address, namespace, kubeconfig, as, out string) error {
	if kubeconfig == "" {
		return fmt.Errorf("no kubeconfig: set -kubeconfig or KUBECONFIG")
	}
	cfg, err := clientcmd.BuildConfigFromFlags("", kubeconfig)
	if err != nil {
		return err
	}
	if as != "" {
		// The API server then checks every call against this user's rights, not the file's.
		cfg.Impersonate = rest.ImpersonationConfig{UserName: as}
	}
	kube, err := kubernetes.NewForConfig(cfg)
	if err != nil {
		return err
	}
	c, err := dial(address, namespace)
	if err != nil {
		return err
	}
	defer c.Close()
	w := worker.New(c, status5m.TaskQueue, worker.Options{})
	w.RegisterWorkflowWithOptions(status5m.StatusWorkflow, workflow.RegisterOptions{Name: status5m.WorkflowName})
	w.RegisterActivity(&status5m.Activities{Kube: kube, OutDir: out})
	fmt.Printf("%s worker started pid=%d queue=%s temporal=%s kube-as=%q out=%s\n", stamp(), os.Getpid(), status5m.TaskQueue, address, as, out)
	err = w.Run(worker.InterruptCh())
	fmt.Printf("%s worker stopped pid=%d\n", stamp(), os.Getpid())
	return err
}

func start(address, namespace, id, note string, wait time.Duration) error {
	c, err := dial(address, namespace)
	if err != nil {
		return err
	}
	defer c.Close()
	if id == "" {
		id = "status5m-" + time.Now().UTC().Format("20060102-150405")
	}
	sent := time.Now().UTC()
	run, err := c.ExecuteWorkflow(context.Background(), client.StartWorkflowOptions{
		ID:        id,
		TaskQueue: status5m.TaskQueue,
		// A run that nobody serves for an hour is given up.
		WorkflowExecutionTimeout: wait + time.Hour,
	}, status5m.WorkflowName, status5m.Request{Wait: wait, Note: note})
	if err != nil {
		return err
	}
	return print(map[string]any{
		"accepted": true, "workflow_id": run.GetID(), "run_id": run.GetRunID(),
		"sent_at": sent.Format(time.RFC3339), "wait": wait.String(), "due_about": sent.Add(wait).Format(time.RFC3339),
	})
}

func result(address, namespace, id string) error {
	c, err := dial(address, namespace)
	if err != nil {
		return err
	}
	defer c.Close()
	var res status5m.Result
	if err := c.GetWorkflow(context.Background(), id, "").Get(context.Background(), &res); err != nil {
		return err
	}
	return print(res)
}

func state(address, namespace, id string) error {
	c, err := dial(address, namespace)
	if err != nil {
		return err
	}
	defer c.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	v, err := c.QueryWorkflow(ctx, id, "", status5m.QueryState)
	if err != nil {
		return err
	}
	var st status5m.State
	if err := v.Get(&st); err != nil {
		return err
	}
	return print(st)
}

// replay reads the history of a run from the server and runs the workflow code against it. It
// fails if the code would now take a different step than the one recorded.
func replay(address, namespace, id string) error {
	c, err := dial(address, namespace)
	if err != nil {
		return err
	}
	defer c.Close()
	r := worker.NewWorkflowReplayer()
	r.RegisterWorkflowWithOptions(status5m.StatusWorkflow, workflow.RegisterOptions{Name: status5m.WorkflowName})
	exec := workflow.Execution{ID: id}
	if err := r.ReplayWorkflowExecution(context.Background(), c.WorkflowService(), nil, namespace, exec); err != nil {
		return err
	}
	return print(map[string]any{"replayed": true, "workflow_id": id})
}

// events prints the history of a run as the server holds it: event id, server time, type and the
// part of the event that says what it is. No payload is printed. The last lines give the times
// the lab asks for.
func events(address, namespace, id string) error {
	c, err := dial(address, namespace)
	if err != nil {
		return err
	}
	defer c.Close()
	var started, fired, delivered time.Time
	scheduled := map[int64]string{} // event id of ActivityTaskScheduled -> activity name
	it := c.GetWorkflowHistory(context.Background(), id, "", false, enumspb.HISTORY_EVENT_FILTER_TYPE_ALL_EVENT)
	for it.HasNext() {
		e, err := it.Next()
		if err != nil {
			return err
		}
		at, detail := e.GetEventTime().AsTime().UTC(), ""
		switch e.GetEventType() {
		case enumspb.EVENT_TYPE_WORKFLOW_EXECUTION_STARTED:
			a := e.GetWorkflowExecutionStartedEventAttributes()
			started, detail = at, fmt.Sprintf("type=%s queue=%s by=%s", a.GetWorkflowType().GetName(), a.GetTaskQueue().GetName(), a.GetIdentity())
		case enumspb.EVENT_TYPE_WORKFLOW_TASK_STARTED:
			detail = "by=" + e.GetWorkflowTaskStartedEventAttributes().GetIdentity()
		case enumspb.EVENT_TYPE_WORKFLOW_TASK_COMPLETED:
			detail = "by=" + e.GetWorkflowTaskCompletedEventAttributes().GetIdentity()
		case enumspb.EVENT_TYPE_WORKFLOW_TASK_TIMED_OUT:
			detail = "timeout=" + e.GetWorkflowTaskTimedOutEventAttributes().GetTimeoutType().String()
		case enumspb.EVENT_TYPE_WORKFLOW_TASK_FAILED:
			detail = "cause=" + e.GetWorkflowTaskFailedEventAttributes().GetCause().String()
		case enumspb.EVENT_TYPE_TIMER_STARTED:
			a := e.GetTimerStartedEventAttributes()
			detail = fmt.Sprintf("timer=%s for=%s", a.GetTimerId(), a.GetStartToFireTimeout().AsDuration())
		case enumspb.EVENT_TYPE_TIMER_FIRED:
			fired, detail = at, "timer="+e.GetTimerFiredEventAttributes().GetTimerId()
		case enumspb.EVENT_TYPE_ACTIVITY_TASK_SCHEDULED:
			a := e.GetActivityTaskScheduledEventAttributes()
			scheduled[e.GetEventId()] = a.GetActivityType().GetName()
			detail = "activity=" + a.GetActivityType().GetName()
		case enumspb.EVENT_TYPE_ACTIVITY_TASK_STARTED:
			a := e.GetActivityTaskStartedEventAttributes()
			detail = fmt.Sprintf("activity=%s attempt=%d by=%s", scheduled[a.GetScheduledEventId()], a.GetAttempt(), a.GetIdentity())
		case enumspb.EVENT_TYPE_ACTIVITY_TASK_COMPLETED:
			a := e.GetActivityTaskCompletedEventAttributes()
			name := scheduled[a.GetScheduledEventId()]
			if name == "DeliverStatus" {
				delivered = at
			}
			detail = fmt.Sprintf("activity=%s by=%s", name, a.GetIdentity())
		case enumspb.EVENT_TYPE_ACTIVITY_TASK_FAILED:
			a := e.GetActivityTaskFailedEventAttributes()
			detail = fmt.Sprintf("activity=%s by=%s", scheduled[a.GetScheduledEventId()], a.GetIdentity())
		}
		fmt.Printf("%d\t%s\t%s\t%s\n", e.GetEventId(), at.Format("2006-01-02T15:04:05.000Z"), e.GetEventType(), detail)
	}
	line := func(what string, at time.Time) {
		if at.IsZero() {
			fmt.Printf("# %-44s not in the history\n", what)
			return
		}
		fmt.Printf("# %-44s %s  (%s after the request)\n", what, at.Format("2006-01-02T15:04:05.000Z"), at.Sub(started).Round(10*time.Millisecond))
	}
	fmt.Printf("# %-44s %s\n", "request (WorkflowExecutionStarted):", started.Format("2006-01-02T15:04:05.000Z"))
	line("timer fired (TimerFired):", fired)
	line("delivery (DeliverStatus completed):", delivered)
	return nil
}

func print(v any) error {
	enc := json.NewEncoder(os.Stdout)
	enc.SetIndent("", "  ")
	return enc.Encode(v)
}
