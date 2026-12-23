# Synthetic test of lab5/src/check-history.py. Every planted value is made up and is put together
# at run time from pieces, so that this file and its output hold no secret-looking text.
import base64, json, subprocess, sys
CHECK = "lab5/src/check-history.py"
b = lambda s: base64.b64encode(s.encode()).decode()
part = lambda n: ("Zz9Qw4Er7Ty1Ui3Op5As8Df6" * 4)[:n]
SECRETS = {
 "fake JWT": "e" + "yJ" + part(24) + "." + part(30) + "." + part(30),
 "KUBE" + "_TOKEN name": "KUBE" + "_TOKEN: x",
 "fake AIza key": "AI" + "za" + part(35),
 "fake sk key": "s" + "k-" + part(32),
 "fake xat key": "xa" + "t_" + part(24),
 "fake github_pat": "github" + "_pat_" + part(40),
}
def history(data):
    return json.dumps({"events": [
      {"eventId": "1", "eventType": "EVENT_TYPE_WORKFLOW_EXECUTION_STARTED",
       "workflowExecutionStartedEventAttributes": {"input": {"payloads": [
         {"metadata": {"encoding": b("json/plain")}, "data": data}]}}}]})
def run(text, *a):
    p = subprocess.run([sys.executable, "-I", CHECK, *a], input=text, capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr
bad = 0
def case(name, text, want, planted=None):
    global bad
    rc, out, err = run(text)
    rcd, outd, errd = run(text, "--decode")
    leak = planted is not None and (planted in out + err + outd + errd)
    ok = rc == want and (rcd == want if text.startswith("{") else True) and not leak
    bad += not ok
    summary = [l for l in out.splitlines() if l.startswith("input")][0].split("json=")[1]
    print(f"{'ok  ' if ok else 'MISS'} {name}: exit {rc}, --decode exit {rcd} (want {want}); json={summary}; value printed: {leak}")
for n, s in SECRETS.items():
    obj = json.dumps({"input": {"text": "before " + s + " after"}})
    case(n + ", in a base64 payload", history(b(obj)), 3, s)
    case(n + ", nested base64 in a payload", history(b(json.dumps({"template": b("env: " + s + " end")}))), 3, s)
    case(n + ", base64 in plain text (describe output)", "Input  " + b(obj) + "\nStatus x", 3, s)
    case(n + ", at the start of a line in a payload", history(b(json.dumps({"log": "line one\n" + s + "\nline"}))), 3, s)
    case(n + ", nested base64 at the start of a line", history(b(json.dumps({"log": "line one\n" + b("env: " + s + " end") + "\nline"}))), 3, s)
clean = json.dumps({"input": {"text": "Deployment demo-web is ready", "n": 1}})
case("clean payload", history(b(clean)), 0)
rc, out, _ = run(history(b(clean)), "--decode")
ok = rc == 0 and "Deployment demo-web is ready" in out; bad += not ok
print("ok  " if ok else "MISS", "clean payload is printed decoded with --decode")
binary = base64.b64encode(bytes([0xff, 0xfe, 0x00, 0x9c]) * 12).decode()
case("undecodable (binary) payload is counted and refused", history(binary), 3)
print("-- cases added in round 2")
def wrap(t, n=76):
    return "\n".join(t[i:i + n] for i in range(0, len(t), n))
for n, s in SECRETS.items():
    case(n + ", as an object key", history(b(json.dumps({"env": {s: 1}}))), 3, s)
    case(n + ", base64 as an object key", history(b(json.dumps({"env": {b("env: " + s + " end"): 1}}))), 3, s)
    inner = json.dumps({"env": [{"value": "x\n" + s}]})
    case(n + ", in JSON inside a string", history(b(json.dumps({"result": inner}))), 3, s)
    case(n + ", base64 in JSON inside a string", history(b(json.dumps({"result": json.dumps({"log": "x\n" + b("env: " + s + " end")})}))), 3, s)
    # 51 letters and a space: the secret starts 5 bytes before the end of the first 76-character line
    case(n + ", split by a line end inside base64", history(b(json.dumps({"cert": wrap(b("p" * 51 + " " + s + " end of the text"))}))), 3, s)
    case(n + ", base64 after an escaped line end in a query answer (text)",
         "Query result:\n  QueryResult  " + json.dumps({"Report": "x\n" + b("env: " + s + " end")}), 3, s)
print("wrong results:", bad)
sys.exit(1 if bad else 0)
