import json, os, subprocess, tempfile, sys

ENV = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"]}
BASE = "    image: alpine:3.20\n    pull_policy: never\n    command: [\"sleep\", \"infinity\"]\n"

def svc(name, extra=""):
    return f"  {name}:\n{BASE}{extra}"

CASES = {
 "invalid_condition_ready": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_ready\n") + svc("db"),
 "invalid_condition_healthy": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: healthy\n") + svc("db"),
 "invalid_condition_completed": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_completed\n") + svc("db"),
 "list_item_map": "services:\n" + svc("web", "    depends_on:\n      - db:\n          condition: service_healthy\n") + svc("db"),
 "list_item_map_inline": "services:\n" + svc("web", "    depends_on:\n      - db: {condition: service_healthy}\n") + svc("db"),
 "long_no_condition_empty": "services:\n" + svc("web", "    depends_on:\n      db: {}\n") + svc("db"),
 "long_restart_only": "services:\n" + svc("web", "    depends_on:\n      db:\n        restart: true\n") + svc("db"),
 "long_required_only": "services:\n" + svc("web", "    depends_on:\n      db:\n        required: false\n") + svc("db"),
 "long_null_value": "services:\n" + svc("web", "    depends_on:\n      db:\n") + svc("db"),
 "cycle_two": "services:\n" + svc("web", "    depends_on: [db]\n") + svc("db", "    depends_on: [web]\n"),
 "cycle_three": "services:\n" + svc("a", "    depends_on: [b]\n") + svc("b", "    depends_on: [c]\n") + svc("c", "    depends_on: [a]\n"),
 "cycle_self": "services:\n" + svc("web", "    depends_on: [web]\n"),
 "cycle_optional": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n        required: false\n") + svc("db", "    depends_on: [web]\n"),
 "optional_undefined": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n        required: false\n"),
 "required_undefined": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n"),
 "short_undefined": "services:\n" + svc("web", "    depends_on: [db]\n"),
 "version_38_condition": "version: \"3.8\"\nservices:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_healthy\n") + svc("db", "    healthcheck:\n      test: [\"CMD\", \"true\"]\n"),
 "version_24_condition": "version: \"2.4\"\nservices:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_healthy\n") + svc("db", "    healthcheck:\n      test: [\"CMD\", \"true\"]\n"),
 "string_depends_on": "services:\n" + svc("web", "    depends_on: db\n") + svc("db"),
 "restart_string": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n        restart: \"yes\"\n") + svc("db"),
 "required_string": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n        required: \"false\"\n") + svc("db"),
 "unknown_key": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n        timeout: 30s\n") + svc("db"),
 "condition_uppercase": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: SERVICE_HEALTHY\n") + svc("db", "    healthcheck:\n      test: [\"CMD\", \"true\"]\n"),
 "duplicate_list": "services:\n" + svc("web", "    depends_on: [db, db]\n") + svc("db"),
 "healthy_no_healthcheck": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_healthy\n") + svc("db"),
 "completed_ok": "services:\n" + svc("web", "    depends_on:\n      migrate:\n        condition: service_completed_successfully\n") + svc("migrate"),
 "links_cycle": "services:\n" + svc("web", "    links: [db]\n") + svc("db", "    depends_on: [web]\n"),
 "condition_null": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition:\n") + svc("db"),
}

def run(name, text):
    d = tempfile.mkdtemp(prefix="dep-cfg-")
    with open(os.path.join(d, "compose.yaml"), "w") as f:
        f.write(text)
    p = subprocess.run(["docker", "compose", "-p", "depcfg" + name.replace("_", "")[:20].lower(), "config", "--format", "json"],
                       cwd=d, env=ENV, capture_output=True, text=True, timeout=120)
    out = {"exit": p.returncode, "stderr": p.stderr.strip()[-400:]}
    if p.returncode == 0:
        cfg = json.loads(p.stdout)
        out["depends_on"] = {k: v.get("depends_on") for k, v in cfg["services"].items() if v.get("depends_on")}
    return out

results = {n: run(n, t) for n, t in CASES.items()}
json.dump(results, open(sys.argv[1], "w"), indent=1)
print("done", len(results))
