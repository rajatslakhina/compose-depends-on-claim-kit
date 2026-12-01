/// The sentences the kit writes for a flagged claim.
enum Wording {
    static func correction(_ kind: DependsOnClaim.Kind) -> String {
        switch kind {
        case let .rule(rule, _):
            rule.correction
        case let .wait(dependent, dependency, stated, actual):
            "In this file `\(dependent)` waits for `\(dependency)` to \(actual.phrase), not to \(stated.phrase)"
                + (actual == .started ? ": `depends_on` without a condition only orders the start." : ".")
        case let .restartFollows(dependency, dependent, _, restartTrue):
            restartTrue
                ? "`\(dependent)` waits for `\(dependency)` with `restart: true`, so `docker compose restart "
                    + "\(dependency)` restarts `\(dependent)` too."
                : "`docker compose restart \(dependency)` restarts only `\(dependency)` here: `\(dependent)`'s entry "
                    + "for it has no `restart: true`."
        case let .problem(finding):
            problem(finding)
        }
    }

    static func problem(_ finding: DependsOnProblemFinding) -> String {
        if finding.line == 0 {
            return "`\(finding.detail):` under a `depends_on` entry: compose refuses the file (\"Additional property "
                + "\(finding.detail) is not allowed\"); a dependency takes only `condition`, `required` and `restart`, "
                + "and timing belongs in the dependency's `healthcheck:`."
        }
        let owner = "`\(finding.subject)`'s `depends_on` (line \(finding.line))"
        return switch finding.problem {
        case .invalidCondition:
            "`condition: \(finding.detail)` in \(owner): compose refuses the file; `condition` must be "
                + "`service_started`, `service_healthy` or `service_completed_successfully`."
        case .conditionMissing:
            "`\(finding.detail)` in \(owner) has no `condition:`: in the long form compose refuses it (\"condition is "
                + "required\"); add `condition: service_started` for plain start order."
        case .listItemNotName:
            "`\(finding.detail)` in the list of \(owner) is not a service name: compose refuses the file "
                + "(\"depends_on.0 must be a string\"); to give a condition, write `depends_on:` as a mapping, with "
                + "`condition:` under the service."
        case .unknownDependencyKey:
            "`\(finding.detail)` in \(owner): compose refuses the file (\"Additional property ... is not "
                + "allowed\"); a dependency takes only `condition`, `required` and `restart`, and timing belongs in "
                + "the dependency's `healthcheck:`."
        case .dependsOnNotList:
            "`depends_on: \(finding.detail)` for `\(finding.subject)` (line \(finding.line)) is a plain string: "
                + "compose refuses the file (\"depends_on must be a list\"); write `depends_on: [\(finding.detail)]`."
        case .dependencyNotMapping:
            "`\(finding.detail)` in \(owner): in the long form each service takes a mapping with `condition:` inside; "
                + "compose refuses anything else."
        case .duplicateDependency:
            "`\(finding.detail)` is listed twice in \(owner): compose refuses the file (\"array items must be "
                + "unique\")."
        case .invalidFlag:
            "`\(finding.detail)` in \(owner): compose refuses the file; `required` takes `true` or `false`, and "
                + "`restart` a boolean."
        case .dependencyCycle:
            "`\(finding.detail)`: these services wait for each other, so compose refuses the project (\"dependency "
                + "cycle detected\"); one of them must not depend on the other."
        }
    }
}

extension DependsOnRule {
    /// What is so, for the rule stated wrongly.
    var correction: String {
        switch canonical(affirmed: true).0 {
        case .conditionWatchesAfterStart:
            "A `depends_on` condition is checked once, before the dependent starts; when the dependency turns "
                + "unhealthy later, compose neither stops nor restarts the dependent."
        case .failedDependencyStillStarts:
            "When a `service_healthy` dependency never gets healthy, or a `service_completed_successfully` one exits "
                + "non-zero, `docker compose up` stops (\"dependency failed to start\", \"didn't complete "
                + "successfully\") and the dependent is never started; only `required: false` makes compose warn "
                + "and go on."
        case .restartTrueOnCrash:
            "`restart: true` follows only explicit Compose operations such as `docker compose restart`; when the "
                + "dependency crashes or its restart policy restarts it, the dependent keeps running."
        case .optionalAllowsUndefined:
            "`required: false` does not let a service depend on one the file leaves out: compose still refuses the "
                + "project (\"depends on undefined service\"); it covers a defined service that is not started or "
                + "fails."
        case .optionalFailureStopsStart:
            "With `required: false`, compose only warns (\"optional dependency ... failed to start\") and starts the "
                + "dependent anyway."
        case .stopIgnoresDependencies:
            "`docker compose stop` and `down` follow `depends_on` too: they stop dependents first, in reverse "
                + "dependency order."
        case .oneShotRunsOnce:
            "A `service_completed_successfully` dependency is not remembered: every `docker compose up` starts the "
                + "exited container again, so the one-shot job runs again and the dependent waits for it each time."
        case .shortFormWaitsForHealth:
            "The short form (`depends_on: [db]`) is `condition: service_started`: it waits only for the dependency's "
                + "container to start and ignores its healthcheck; only `condition: service_healthy` waits for it."
        case .longFormConditionOptional:
            "In the long form compose needs `condition:` on every entry (\"condition is required\"); write "
                + "`condition: service_started` for plain start order."
        default:
            "Docker Compose v2 (`docker compose`) accepts conditions in any file and treats `version:` as obsolete; "
                + "only the old docker-compose 1.x refused them in a 3.x file, and `docker stack deploy` ignores "
                + "`depends_on` altogether."
        }
    }
}
