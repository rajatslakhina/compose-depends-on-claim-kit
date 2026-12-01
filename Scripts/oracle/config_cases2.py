import json, os, subprocess, tempfile, sys

ENV = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"]}
BASE = "    image: alpine:3.20\n    pull_policy: never\n    command: [\"sleep\", \"infinity\"]\n"

def svc(name, extra=""):
    return f"  {name}:\n{BASE}{extra}"

CASES = {
 "accepted_long_full": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_healthy\n        restart: true\n        required: true\n") + svc("db", "    healthcheck:\n      test: [\"CMD\", \"true\"]\n"),
 "accepted_short_list": "services:\n" + svc("web", "    depends_on:\n      - db\n      - cache\n") + svc("db", "") + svc("cache", ""),
 "accepted_flow_list": "services:\n" + svc("web", "    depends_on: [db, cache]\n") + svc("db", "") + svc("cache", ""),
 "accepted_x_key": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n        x-note: hi\n") + svc("db", ""),
 "accepted_restart_false": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n        restart: false\n") + svc("db", ""),
 "accepted_empty_list": "services:\n" + svc("web", "    depends_on: []\n"),
 "accepted_empty_map": "services:\n" + svc("web", "    depends_on: {}\n"),
 "accepted_completed_chain": "services:\n" + svc("web", "    depends_on:\n      migrate:\n        condition: service_completed_successfully\n") + svc("migrate", "    depends_on:\n      db:\n        condition: service_healthy\n") + svc("db", "    healthcheck:\n      test: [\"CMD\", \"true\"]\n"),
 "accepted_quoted_condition": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: \"service_started\"\n") + svc("db", ""),
 "accepted_diamond": "services:\n" + svc("web", "    depends_on: [api, worker]\n") + svc("api", "    depends_on: [db]\n") + svc("worker", "    depends_on: [db]\n") + svc("db", ""),
 "accepted_links": "services:\n" + svc("web", "    links: [db]\n") + svc("db", ""),
 "accepted_required_false_defined": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_healthy\n        required: false\n") + svc("db", ""),
 "refused_condition_list": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: [service_healthy]\n") + svc("db", ""),
 "refused_condition_typo_started": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_start\n") + svc("db", ""),
 "refused_condition_running": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_running\n") + svc("db", ""),
 "refused_value_true": "services:\n" + svc("web", "    depends_on:\n      db: true\n") + svc("db", ""),
 "refused_value_string": "services:\n" + svc("web", "    depends_on:\n      db: service_healthy\n") + svc("db", ""),
 "refused_list_number": "services:\n" + svc("web", "    depends_on: [1]\n") + svc("db", ""),
 "refused_restart_number": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n        restart: 3\n") + svc("db", ""),
 "refused_required_yes": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_started\n        required: yes\n") + svc("db", ""),
 "refused_key_interval": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_healthy\n        interval: 5s\n") + svc("db", "    healthcheck:\n      test: [\"CMD\", \"true\"]\n"),
 "refused_key_wait": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_healthy\n        wait: true\n") + svc("db", "    healthcheck:\n      test: [\"CMD\", \"true\"]\n"),
 "refused_cycle_long": "services:\n" + svc("web", "    depends_on:\n      db:\n        condition: service_healthy\n") + svc("db", "    depends_on:\n      web:\n        condition: service_started\n    healthcheck:\n      test: [\"CMD\", \"true\"]\n"),
 "refused_list_map_mixed": "services:\n" + svc("web", "    depends_on:\n      - cache\n      - db:\n          condition: service_healthy\n") + svc("db", "") + svc("cache", ""),
 "refused_duplicate_block": "services:\n" + svc("web", "    depends_on:\n      - db\n      - db\n") + svc("db", ""),
 "refused_cycle_four": "services:\n" + svc("a", "    depends_on: [b]\n") + svc("b", "    depends_on: [c]\n") + svc("c", "    depends_on: [d]\n") + svc("d", "    depends_on: [b]\n"),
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
