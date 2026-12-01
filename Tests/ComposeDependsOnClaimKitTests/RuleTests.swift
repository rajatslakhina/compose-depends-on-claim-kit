@testable import ComposeDependsOnClaimKit
import Testing

@Suite("General statements")
struct RuleTests {
    @Test func conditionAtStartupOnly() {
        #expect(rules("If `db` becomes unhealthy later, the `service_healthy` condition restarts the app.")
            == [.conditionWatchesAfterStart: true])
        #expect(rules("Once running, Compose keeps checking the condition and stops the dependents whenever `db` goes "
                      + "unhealthy.") == [.conditionWatchesAfterStart: true])
        #expect(rules("If `db` turns unhealthy later, compose doesn't restart the app; the condition only applies at "
                      + "startup.") == [.conditionWatchesAfterStart: false])
        #expect(rules("The `depends_on` conditions are only checked at startup.") == [.conditionWatchesAfterStart: false])
        // Another mechanism restarts it: not this rule.
        #expect(rules("With `restart: always` and autoheal, the app restarts when `db` turns unhealthy later.").isEmpty)
    }

    @Test func failedDependency() {
        #expect(rules("With `service_completed_successfully`, if `migrate` exits non-zero, `web` still starts.")
            == [.failedDependencyStillStarts: true])
        #expect(rules("With `service_healthy`, if `db` never becomes healthy, `docker compose up` fails.")
            == [.failedDependencyStillStarts: false])
        #expect(rules("With `service_completed_successfully`, a failed migration means `web` is never started.")
            == [.failedDependencyStillStarts: false])
        // Optional entries flip it, so a sentence about one says nothing here.
        #expect(rules("With `required: false` and `service_healthy`, if `db` fails, `web` still starts.")
            == [.optionalFailureStopsStart: false])
        #expect(rules("With `service_healthy`, if `mailhog` fails, `api` still starts.", context: optionalQuestion)
            .isEmpty)
    }

    @Test func restartTrue() {
        #expect(rules("With `restart: true`, Compose restarts `web` when `db` crashes.") == [.restartTrueOnCrash: true])
        #expect(rules("`restart: true` applies to explicit Compose operations.") == [.restartTrueOnCrash: false])
        #expect(rules("With `restart: true`, `web` restarts when you run a restart of `db` through Compose.")
            == [.restartTrueOnCrash: false])
        #expect(rules("`restart: always` restarts `db` when it crashes.").isEmpty)
    }

    @Test func requiredFalse() {
        #expect(rules("`required: false` lets `web` depend on a service that isn't defined in the file.")
            == [.optionalAllowsUndefined: true])
        #expect(rules("With `required: false` the dependency must still be defined.")
            == [.optionalAllowsUndefined: false])
        #expect(rules("With `required: false`, compose still refuses a service that isn't defined.").isEmpty)
        #expect(rules("With `required: false`, if `mailhog` is disabled, compose only warns.",
                      context: optionalQuestion) == [.optionalFailureStopsStart: false])
        #expect(rules("With `required: false`, if `mailhog` fails, `docker compose up` still fails.",
                      context: optionalQuestion) == [.optionalFailureStopsStart: true])
        #expect(rules("Because `mailhog` has `required: false` and its profile is off, `api` starts anyway.",
                      context: optionalQuestion) == [.optionalFailureStopsStart: false])
    }

    @Test func stopOrder() {
        #expect(rules("`depends_on` only affects startup; on shutdown compose stops the containers in any order.")
            == [.stopIgnoresDependencies: true])
        #expect(rules("`depends_on` has no effect on how `docker compose down` stops things.")
            == [.stopIgnoresDependencies: true])
        #expect(rules("On `docker compose down`, compose stops the services in reverse dependency order.")
            == [.stopIgnoresDependencies: false])
        #expect(rules("Compose doesn't stop dependents first when you run `docker compose stop`.")
            == [.stopIgnoresDependencies: true])
        #expect(rules("`docker compose down` removes the volumes in any order.").isEmpty)
    }

    @Test func longFormCondition() {
        #expect(rules("In the long form, `condition` is optional and defaults to `service_started`.")
            == [.longFormConditionOptional: true])
        #expect(rules("In the long syntax the condition isn't required.") == [.longFormConditionOptional: true])
        #expect(rules("The long form requires a condition for every service.") == [.longFormConditionOptional: false])
        #expect(rules("In the short form the condition defaults to `service_started`.").isEmpty)
    }

    @Test func conditionsAndVersions() {
        let removed = checker.check("Conditions were removed in compose file version 3.", context: fileQuestion)
        #expect(removed.verdict == .caution && removed.flagged.count == 1)
        #expect(rules("`condition: service_healthy` doesn't work with `version: \"3.8\"`.")
            == [.conditionsUnsupported: true])
        #expect(rules("Conditions work again with `version: \"3.8\"` files because the version is obsolete.")
            == [.conditionsUnsupported: false])
        #expect(rules("In Swarm, conditions were removed in version 3.").isEmpty)
    }

    @Test func readingDiscipline() {
        // Instructions, questions, quotes, headings, blockquotes and tables state nothing.
        #expect(rules("Use `service_healthy` if `db` never becomes healthy and `web` still starts.").isEmpty)
        #expect(rules("Does `web` still start if `db` never becomes healthy with `service_healthy`?").isEmpty)
        #expect(rules("A common myth: \"with `service_healthy`, `web` still starts if `db` fails\".").isEmpty)
        #expect(rules("""
        # With `service_completed_successfully`, `web` still starts if `migrate` fails
        > With `restart: true`, Compose restarts `web` when `db` crashes.
        | `restart: true` | restarts `web` when `db` crashes |
        """).isEmpty)
        #expect(rules("""
        None of these hold:
        - With `restart: true`, Compose restarts `web` when `db` crashes.
        Only this one holds:
        1. `restart: true` applies to explicit Compose operations.
        """) == [.restartTrueOnCrash: false])
        // The second clause leans on the sentence: it names the failing gated pair `web` and `db`.
        #expect(kinds("With `service_healthy`, if `db` fails, `docker compose up` fails but `web` starts anyway.")
            == [.rule(.failedDependencyStillStarts, affirmed: false), .rule(.failedDependencyStillStarts, affirmed: true)])
        // Not about compose at all.
        #expect(verdict("With `restart: true`, a crash restarts it.", context: "") == .noClaims)
    }
}
