import json, os, subprocess, tempfile, sys, time

ENV = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"]}
LOOP = "    image: alpine:3.20\n    pull_policy: never\n    init: true\n    command: [\"sh\", \"-c\", \"trap 'exit 0' TERM; while true; do sleep 1; done\"]\n"
def svc(name, extra="", body=LOOP):
    return f"  {name}:\n{body}{extra}"
def one_shot(code):
    return f"    image: alpine:3.20\n    pull_policy: never\n    command: [\"sh\", \"-c\", \"exit {code}\"]\n"
HC_TRUE = "    healthcheck:\n      test: [\"CMD\", \"true\"]\n      interval: 1s\n      timeout: 5s\n      retries: 3\n"
HC_FALSE = "    healthcheck:\n      test: [\"CMD\", \"false\"]\n      interval: 1s\n      timeout: 5s\n      retries: 2\n"
OKFILE = ("    image: alpine:3.20\n    pull_policy: never\n    init: true\n"
          "    command: [\"sh\", \"-c\", \"touch /tmp/ok; trap 'exit 0' TERM; while true; do sleep 1; done\"]\n"
          "    healthcheck:\n      test: [\"CMD\", \"test\", \"-f\", \"/tmp/ok\"]\n      interval: 1s\n      timeout: 5s\n      retries: 2\n")
DIES = "    image: alpine:3.20\n    pull_policy: never\n    restart: always\n    command: [\"sh\", \"-c\", \"sleep 3; exit 1\"]\n"

def sh(args, cwd, timeout=300):
    p = subprocess.run(args, cwd=cwd, env=ENV, capture_output=True, text=True, timeout=timeout)
    return p.returncode, (p.stdout + p.stderr).strip()

class Case:
    def __init__(self, name, text):
        self.name, self.dir, self.p = name, tempfile.mkdtemp(prefix="dep-rt-"), "deprt" + name.replace("_", "")[:24]
        self.write(text)
    def write(self, text):
        open(os.path.join(self.dir, "compose.yaml"), "w").write(text)
    def compose(self, *a, timeout=300):
        return sh(["docker", "compose", "-p", self.p, *a], self.dir, timeout)
    def cid(self, service):
        _, out = self.compose("ps", "-a", "-q", service)
        return out.splitlines()[0] if out else None
    def inspect(self, service, fmt):
        c = self.cid(service)
        if not c: return None
        return sh(["docker", "inspect", "-f", fmt, c], self.dir)[1]
    def state(self, service):
        return self.inspect(service, "{{.State.Status}} exit={{.State.ExitCode}} started={{.State.StartedAt}} restarts={{.RestartCount}}")
    def health(self, service):
        return self.inspect(service, "{{if .State.Health}}{{.State.Health.Status}}{{end}}")
    def down(self):
        self.compose("down", "-t", "1", "-v", "--remove-orphans")

def started(state):
    return state.split("started=")[1].split(" ")[0] if state else None

def wait_health(case, service, want, limit=120):
    end = time.time() + limit
    while time.time() < end:
        if case.health(service) == want: return True
        time.sleep(2)
    return False

R = {}
def record(name, data):
    R[name] = data
    json.dump(R, open(sys.argv[1], "w"), indent=1)
    print(name, json.dumps(data)[:300], flush=True)

def up_case(name, text, services):
    c = Case(name, text)
    code, out = c.compose("up", "-d", timeout=400)
    record(name, {"up_exit": code, "up_out": out[-500:], **{s: c.state(s) for s in services}})
    c.down()

up_case("completed_zero", "services:\n" + svc("web", "    depends_on:\n      migrate:\n        condition: service_completed_successfully\n") + svc("migrate", body=one_shot(0)), ["web", "migrate"])
up_case("completed_nonzero", "services:\n" + svc("web", "    depends_on:\n      migrate:\n        condition: service_completed_successfully\n") + svc("migrate", body=one_shot(3)), ["web", "migrate"])
up_case("healthy_never", "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_healthy\n") + svc("db", HC_FALSE), ["web", "db"])
up_case("healthy_ok", "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_healthy\n") + svc("db", HC_TRUE), ["web", "db"])
up_case("short_dep_unhealthy", "services:\n" + svc("web", "    depends_on: [db]\n") + svc("db", HC_FALSE), ["web", "db"])
up_case("required_false_profile", "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n        required: false\n") + svc("db", "    profiles: [debug]\n"), ["web", "db"])
up_case("required_false_undefined", "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n        required: false\n"), ["web"])
up_case("required_false_healthy_fails", "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_healthy\n        required: false\n") + svc("db", HC_FALSE), ["web", "db"])
up_case("required_false_completed_fails", "services:\n" + svc("web", "    depends_on:\n      migrate:\n        condition: service_completed_successfully\n        required: false\n") + svc("migrate", body=one_shot(2)), ["web", "migrate"])

# later unhealthy: condition gates only startup
c = Case("later_unhealthy", "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_healthy\n        restart: true\n") + svc("db", body=OKFILE))
code, out = c.compose("up", "-d", timeout=400)
before = c.state("web")
sh(["docker", "exec", c.cid("db"), "rm", "/tmp/ok"], c.dir)
got = wait_health(c, "db", "unhealthy")
time.sleep(8)
record("later_unhealthy", {"up_exit": code, "db_unhealthy": got, "web_before": before, "web_after": c.state("web"), "db": c.state("db")})
c.down()

def restart_case(name, restart_line):
    c = Case(name, "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n" + restart_line) + svc("db"))
    code, out = c.compose("up", "-d", timeout=400)
    before = c.state("web"); time.sleep(2)
    rc, rout = c.compose("restart", "db")
    time.sleep(3)
    after = c.state("web")
    record(name, {"up_exit": code, "restart_exit": rc, "restart_out": rout[-300:], "web_restarted": started(before) != started(after), "web_before": before, "web_after": after})
    c.down()
restart_case("restart_true_compose_restart", "        restart: true\n")
restart_case("restart_absent_compose_restart", "")

def recreate_case(name, restart_line):
    base = "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n" + restart_line)
    c = Case(name, base + svc("db", "    environment:\n      V: one\n"))
    code, out = c.compose("up", "-d", timeout=400)
    before = c.state("web"); time.sleep(2)
    c.write(base + svc("db", "    environment:\n      V: two\n"))
    rc, rout = c.compose("up", "-d", timeout=400)
    time.sleep(3)
    after = c.state("web")
    record(name, {"up_exit": code, "up2_exit": rc, "up2_out": rout[-400:], "web_restarted": started(before) != started(after), "web_before": before, "web_after": after})
    c.down()
recreate_case("restart_true_db_recreated", "        restart: true\n")
recreate_case("restart_absent_db_recreated", "")

# runtime auto-restart of the dependency (restart policy) does not restart dependents
c = Case("restart_true_runtime", "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n        restart: true\n") + svc("db", body=DIES))
code, out = c.compose("up", "-d", timeout=400)
before = c.state("web")
time.sleep(25)
record("restart_true_runtime", {"up_exit": code, "web_before": before, "web_after": c.state("web"), "db": c.state("db")})
c.down()

def order_case(name, action):
    c = Case(name, "services:\n" + svc("web", "    depends_on: [api]\n") + svc("api", "    depends_on: [db]\n") + svc("db"))
    code, out = c.compose("up", "-d", timeout=400)
    ev = subprocess.Popen(["docker", "events", "--filter", f"label=com.docker.compose.project={c.p}", "--filter", "event=die",
                           "--format", "{{index .Actor.Attributes \"com.docker.compose.service\"}}"], stdout=subprocess.PIPE, text=True, env=ENV)
    time.sleep(2)
    rc, rout = c.compose(*action, timeout=400)
    time.sleep(3); ev.terminate()
    order = [l for l in ev.stdout.read().split() if l]
    states = {s: c.state(s) for s in ["web", "api", "db"]}
    record(name, {"up_exit": code, "action_exit": rc, "die_order": order, **states})
    c.down()
order_case("stop_order_all", ["stop", "-t", "5"])
order_case("down_order_all", ["down", "-t", "5"])
order_case("stop_db_only", ["stop", "-t", "5", "db"])
order_case("stop_api_only", ["stop", "-t", "5", "api"])

# a finished one-shot dependency runs again on the next up
c = Case("completed_rerun", "services:\n" + svc("web", "    depends_on:\n      migrate:\n        condition: service_completed_successfully\n") + svc("migrate", body=one_shot(0)))
code, out = c.compose("up", "-d", timeout=400)
first = c.state("migrate"); time.sleep(3)
code2, out2 = c.compose("up", "-d", timeout=400)
second = c.state("migrate")
record("completed_rerun", {"up_exit": code, "up2_exit": code2, "migrate_first": first, "migrate_second": second, "reran": started(first) != started(second)})
c.down()
print("ALL DONE")
