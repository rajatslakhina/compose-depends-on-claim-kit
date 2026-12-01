import ComposeDependsOnClaimKit

let question = """
My app runs a migration before it starts. What does Compose do with this file?

```yaml
services:
  web:
    build: .
    depends_on:
      migrate:
        condition: service_completed_successfully
      db:
        condition: service_healthy
        restart: true
      cache:
        condition: service_started
  migrate:
    build: .
    command: ["npm", "run", "migrate"]
    depends_on:
      db:
        condition: service_healthy
  db:
    image: postgres:18
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U postgres"]
      interval: 5s
      retries: 5
  cache:
    image: redis:7
```
"""

let answers: [(title: String, text: String)] = [
    ("Answer 1 (common mistakes)", """
    Compose starts `db` first, and `web` waits until `cache` is healthy. With `service_completed_successfully`, \
    if the migration exits non-zero, `web` still starts. With `restart: true`, Compose restarts `web` when `db` \
    crashes. And if `db` turns unhealthy later, the `service_healthy` condition stops the app until `db` recovers.
    """),
    ("Answer 2 (rewrite)", """
    `migrate` waits until `db` is healthy, and `web` waits until `migrate` has finished. With \
    `service_completed_successfully`, if the migration exits non-zero, `docker compose up` fails. \
    `docker compose restart db` restarts `web` too. `restart: true` only follows explicit Compose operations. The \
    conditions only apply at startup. On shutdown Compose stops the containers in reverse dependency order.
    """),
    ("Answer 3 (a file of its own)", """
    Give `worker` its own entry; in the long form `condition` is optional and defaults to `service_started`:

    ```yaml
    services:
      web:
        build: .
        depends_on:
          - db:
              condition: service_healthy
      worker:
        build: .
        depends_on:
          db:
            restart: true
            timeout: 30s
      db:
        image: postgres:18
    ```

    `depends_on` only affects startup; on shutdown Compose stops the containers in any order.
    """),
    ("Answer 4 (required: false and file versions)", """
    With `required: false`, `web` can depend on a service that isn't defined in the file. Conditions were removed \
    in compose file version 3, so stay on the `2.4` format.
    """)
]

let checker = DependsOnClaimChecker()
print("ComposeDependsOnClaimKit demo: what an answer says depends_on does, checked against the file")
print("")
for (title, text) in answers {
    let report = checker.check(text, context: question)
    print("\(title): \(report.summary)")
    for finding in report.findings {
        let mark = finding.severity == .holds ? "ok   " : finding.severity == .caution ? "check" : "WRONG"
        switch finding.claim.kind {
        case let .rule(rule, affirmed):
            print("  \(mark) rule \(rule.rawValue) stated \(affirmed ? "true" : "false")")
        case let .wait(dependent, dependency, stated, _):
            print("  \(mark) `\(dependent)` waits for `\(dependency)`: \(stated.rawValue)")
        case let .restartFollows(dependency, dependent, stated, _):
            print("  \(mark) `docker compose restart \(dependency)` \(stated ? "restarts" : "leaves") `\(dependent)`")
        case let .problem(problem):
            print("  \(mark) \(problem.problem.rawValue): \(problem.detail)")
        }
    }
    for correction in report.corrections {
        print("    -> \(correction)")
    }
    print("")
}
