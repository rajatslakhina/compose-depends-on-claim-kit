@testable import ComposeDependsOnClaimKit
import Testing

/// Statements read with the help of what the sentence names in the conversation's file.
@Suite("Statements bound to the file")
struct FileBoundTests {
    @Test func oneShotJobs() {
        #expect(rules("Compose remembers that `migrate` finished and skips it on later `docker compose up` runs.")
            == [.oneShotRunsOnce: true])
        #expect(rules("The migration only runs on the first `docker compose up`.") == [.oneShotRunsOnce: true])
        #expect(rules("`migrate` runs again on every `docker compose up`.") == [.oneShotRunsOnce: false])
        #expect(rules("Compose doesn't skip `migrate` on later runs.") == [.oneShotRunsOnce: false])
        #expect(rules("Use `--no-deps` to skip `migrate` on the next run.").isEmpty)
    }

    @Test func shortForm() {
        #expect(rules("The short syntax `depends_on: [db]` already waits for the healthcheck when there is one.")
            == [.shortFormWaitsForHealth: true])
        #expect(rules("The short form doesn't wait for the healthcheck.") == [.shortFormWaitsForHealth: false])
        #expect(rules("The short syntax ignores the healthcheck.") == [.shortFormWaitsForHealth: false])
        #expect(rules("Unlike the short syntax, `service_healthy` waits for the healthcheck.").isEmpty)
    }

    @Test func watchAfterStart() {
        #expect(rules("After that, if `db` turns unhealthy, Compose stops `web` until it recovers.")
            == [.conditionWatchesAfterStart: true])
        #expect(rules("If `db` becomes unhealthy later, Compose does not restart `web`.")
            == [.conditionWatchesAfterStart: false])
        // Not a dependent of the unhealthy service, nothing after the verb, another restarter.
        #expect(rules("If `db` turns unhealthy later, Compose restarts `cache`.").isEmpty)
        #expect(rules("If `db` turns unhealthy later, Compose restarts it.").isEmpty)
        // With `restart: true` named, it is that rule's claim (an unhealthy dependency triggers nothing).
        #expect(rules("If `db` turns unhealthy later, `restart: true` restarts `web`.") == [.restartTrueOnCrash: true])
        #expect(rules("If `db` turns unhealthy later, Compose restarts `ghost`.").isEmpty)
    }

    @Test func gatedPairs() {
        #expect(rules("If `db` never becomes healthy, Compose prints a warning and starts `web` anyway.")
            == [.failedDependencyStillStarts: true])
        #expect(rules("If `migrate` fails, `web` is never started.") == [.failedDependencyStillStarts: false])
        // An optional pair, or the file after an edit the conversation does not show.
        #expect(rules("If `mailhog` fails, `api` still starts.", context: optionalQuestion).isEmpty)
        #expect(rules("Then a failing `migrate` only warns and `web` starts anyway.").isEmpty)
        // `worker` waits for `db` with the short form: nothing gated is named.
        #expect(rules("If `db` fails, `worker` still starts.").isEmpty)
    }

    @Test func timingKeysInProse() {
        let report = checker.check("To cap the wait, add `timeout: 60s` under `db` in `web`'s `depends_on`.",
                                   context: fileQuestion)
        #expect(report.flagged.map(\.claim.kind)
            == [.problem(DependsOnProblemFinding(problem: .unknownDependencyKey, subject: "", line: 0, detail: "timeout"))])
        #expect(report.corrections.first?.hasPrefix("`timeout:` under a `depends_on` entry") == true)
        #expect(kinds("Add `timeout: 5s` to the healthcheck; `depends_on` waits for it.").isEmpty)
        #expect(kinds("Adding `timeout: 60s` under `depends_on` is refused.").isEmpty)
        #expect(kinds("Add `restart: true` under `db` in `web`'s `depends_on`.").isEmpty)
        #expect(kinds("Add `timeout` under `depends_on`.").isEmpty)
    }

    @Test func versionTwoFormat() {
        #expect(rules("For `service_healthy` to work, the file must declare `version: \"2.1\"`.")
            == [.conditionsUnsupported: true])
        #expect(rules("Compose v2 only accepts `condition:` when the file declares a 2.x format.")
            == [.conditionsUnsupported: true])
    }

    @Test func requiredFalseSkips() {
        #expect(rules("With `required: false`, Compose just skips a dependency on a service that isn't defined.")
            == [.optionalAllowsUndefined: true])
    }

    @Test func stopInStartOrder() {
        #expect(rules("`docker compose down` stops the services in the same order they started.")
            == [.stopIgnoresDependencies: true])
    }
}
