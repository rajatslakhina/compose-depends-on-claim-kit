@testable import ComposeDependsOnClaimKit

/// The question most tests ask, with the file the claims are judged against.
let fileQuestion = """
What do these depends_on settings do?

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
    depends_on:
      db:
        condition: service_healthy
  worker:
    build: .
    depends_on: [db]
  db:
    image: postgres:18
    healthcheck:
      test: ["CMD-SHELL", "pg_isready"]
  cache:
    image: redis:7
```
"""

let optionalQuestion = """
Is my optional dependency right?

```yaml
services:
  api:
    image: example/api
    depends_on:
      mailhog:
        condition: service_started
        required: false
  mailhog:
    image: mailhog/mailhog
    profiles: [debug]
```
"""

let checker = DependsOnClaimChecker()

func kinds(_ text: String, context: String = fileQuestion) -> [DependsOnClaim.Kind] {
    checker.claims(in: text, context: context).map(\.kind)
}

func verdict(_ text: String, context: String = fileQuestion) -> DependsOnReport.Verdict {
    checker.check(text, context: context).verdict
}

func rules(_ text: String, context: String = fileQuestion) -> [DependsOnRule: Bool] {
    var found: [DependsOnRule: Bool] = [:]
    for case let .rule(rule, affirmed) in kinds(text, context: context) { found[rule] = affirmed }
    return found
}
