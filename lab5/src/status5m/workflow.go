// Package status5m is lab 5, item L5.2: "status in 5 minutes" as a Temporal workflow.
//
// A request starts StatusWorkflow. The workflow waits on a durable timer (the timer lives in the
// Temporal server, not in this process), then one activity reads the cluster status and a second
// one delivers it. The workflow function itself reads no clock, no file and no network: it only
// orders the steps, so Temporal can replay it after a worker restart.
package status5m

import (
	"time"

	"go.temporal.io/sdk/temporal"
	"go.temporal.io/sdk/workflow"
)

const (
	// TaskQueue is the queue the worker serves and the starter writes to.
	TaskQueue = "status5m"
	// WorkflowName is the registered name of StatusWorkflow.
	WorkflowName = "StatusWorkflow"
	// QueryState is the name of the query that says where a run is.
	QueryState = "state"
	// DefaultWait is the wait when the request names none.
	DefaultWait = 5 * time.Minute
)

// Request asks for one status.
type Request struct {
	Wait time.Duration // time between the request and the status; 0 means DefaultWait
	Note string        // free text of the requester, kept in the history
}

// State is the answer to the state query.
type State struct {
	Phase       string    // waiting, collecting, delivering, delivered
	RequestedAt time.Time // when the server accepted the request
	DueAt       time.Time // RequestedAt plus the wait
}

// Result is what a finished run returns.
type Result struct {
	RequestedAt time.Time     // when the server accepted the request (start time of the workflow)
	DueAt       time.Time     // RequestedAt plus the wait
	TimerFor    time.Duration // length of the timer the workflow started
	Status      ClusterStatus // what CollectStatus read
	Receipt     Receipt       // what DeliverStatus did
}

// acts is only used to name the activities; the worker registers the real value.
var acts *Activities

// StatusWorkflow waits until the status is due, collects it and delivers it.
func StatusWorkflow(ctx workflow.Context, req Request) (Result, error) {
	wait := req.Wait
	if wait <= 0 {
		wait = DefaultWait
	}
	info := workflow.GetInfo(ctx)
	// The server's start time, not this worker's clock: if no worker was up when the request
	// came, the wait still counts from the request.
	res := Result{RequestedAt: info.WorkflowStartTime, DueAt: info.WorkflowStartTime.Add(wait)}
	st := State{Phase: "waiting", RequestedAt: res.RequestedAt, DueAt: res.DueAt}
	if err := workflow.SetQueryHandler(ctx, QueryState, func() (State, error) { return st, nil }); err != nil {
		return res, err
	}

	// The durable timer. workflow.Now is the time recorded in the history, so a replay gets the
	// same value. Without this block the status would be collected at once.
	if res.TimerFor = res.DueAt.Sub(workflow.Now(ctx)); res.TimerFor > 0 {
		if err := workflow.Sleep(ctx, res.TimerFor); err != nil {
			return res, err
		}
	}

	// Every side effect is an activity. A failed attempt is retried a fixed number of times;
	// an error that cannot succeed (bad access rights) is marked non-retryable by the activity.
	actx := workflow.WithActivityOptions(ctx, workflow.ActivityOptions{
		StartToCloseTimeout: 30 * time.Second,
		RetryPolicy: &temporal.RetryPolicy{
			InitialInterval:    2 * time.Second,
			BackoffCoefficient: 2,
			MaximumInterval:    20 * time.Second,
			MaximumAttempts:    5,
		},
	})
	st.Phase = "collecting"
	if err := workflow.ExecuteActivity(actx, acts.CollectStatus).Get(ctx, &res.Status); err != nil {
		return res, err
	}
	st.Phase = "delivering"
	d := Delivery{WorkflowID: info.WorkflowExecution.ID, Note: req.Note, RequestedAt: res.RequestedAt, DueAt: res.DueAt, Status: res.Status}
	if err := workflow.ExecuteActivity(actx, acts.DeliverStatus, d).Get(ctx, &res.Receipt); err != nil {
		return res, err
	}
	st.Phase = "delivered"
	return res, nil
}
