/// A general statement about `depends_on`, never one where the Docker docs and Docker Compose 2.32.4 disagree. One
/// rule, the one-shot rerun, rests on Compose 2.32.4 alone: the docs say nothing about it.
/// Where they differ (whether recreating a dependency restarts dependents without `restart: true`, whether
/// `docker compose stop db` stops what depends on it) the kit reads nothing.
public enum DependsOnRule: String, Sendable, Hashable, CaseIterable {
    /// Compose stops or restarts a dependent when its dependency turns unhealthy later. Wrong: a condition is
    /// checked once, before the dependent starts.
    case conditionWatchesAfterStart
    /// A condition only gates the start. Holds.
    case conditionOnlyAtStartup
    /// A dependent still starts when a `service_healthy` dependency never gets healthy, or a
    /// `service_completed_successfully` one exits non-zero. Wrong: `up` stops ("dependency failed to start",
    /// "didn't complete successfully: exit 3") and the dependent is never started.
    case failedDependencyStillStarts
    /// A failed dependency stops the dependent's start. Holds.
    case failedDependencyStopsStart
    /// `restart: true` restarts the dependent when the dependency crashes or the runtime restarts it. Wrong: only an
    /// explicit Compose operation (`docker compose restart`) counts.
    case restartTrueOnCrash
    /// `restart: true` follows `docker compose restart` of the dependency. Holds.
    case restartTrueOnComposeRestart
    /// `required: false` lets a service depend on one the file does not define. Wrong: compose still refuses the
    /// project ("depends on undefined service").
    case optionalAllowsUndefined
    /// An optional dependency must still be defined. Holds.
    case optionalNeedsDefinition
    /// With `required: false`, a dependency that fails or is not started still stops `up`. Wrong: compose warns
    /// ("optional dependency \"db\" failed to start") and starts the dependent.
    case optionalFailureStopsStart
    /// With `required: false`, compose only warns. Holds.
    case optionalFailureOnlyWarns
    /// `depends_on` has no effect on stopping: compose stops services in any order. Wrong: `stop` and `down` stop
    /// dependents first, in reverse dependency order.
    case stopIgnoresDependencies
    /// Compose stops dependents before their dependencies. Holds.
    case stopsDependentsFirst
    /// A one-shot `service_completed_successfully` dependency runs only on the first `up`, and later runs skip it.
    /// Wrong: `docker compose up` starts the exited container again every time.
    case oneShotRunsOnce
    /// The one-shot dependency runs again on every `up`. Holds.
    case oneShotRunsEveryUp
    /// The short form (`depends_on: [db]`) waits for the dependency's healthcheck. Wrong: it is `service_started`;
    /// only `condition: service_healthy` waits for the healthcheck.
    case shortFormWaitsForHealth
    /// The short form waits only for the container to start. Holds.
    case shortFormWaitsForStart
    /// In the long form, `condition` may be left out (it defaults to `service_started`). Wrong: compose refuses
    /// the entry ("condition is required").
    case longFormConditionOptional
    /// The long form needs `condition`. Holds.
    case longFormNeedsCondition
    /// Conditions were removed in compose file version 3 and do not work there. A caveat, not wrong: Docker
    /// Compose v2 accepts them in any file (the `version:` key is obsolete); only the old docker-compose 1.x refused
    /// them in a 3.x file, and Swarm ignores `depends_on` altogether.
    case conditionsUnsupported
    /// Docker Compose v2 accepts conditions whatever `version:` says. Holds.
    case conditionsSupported

    public var holds: Bool {
        [.conditionOnlyAtStartup, .failedDependencyStopsStart, .restartTrueOnComposeRestart, .optionalNeedsDefinition,
         .optionalFailureOnlyWarns, .stopsDependentsFirst, .oneShotRunsEveryUp, .shortFormWaitsForStart,
         .longFormNeedsCondition, .conditionsSupported]
            .contains(self)
    }

    /// Stated, it needs a second look rather than a correction: it is right for some setups.
    public var isCaveat: Bool {
        self == .conditionsUnsupported
    }

    /// The rule that says the opposite.
    var opposite: DependsOnRule {
        let all = Self.allCases
        let index = all.indices.reduce(0) { all[$1] == self ? $1 : $0 }
        return all[index.isMultiple(of: 2) ? index + 1 : index - 1]
    }

    /// The rule and whether it is stated true, written with the not-holding rule of its pair.
    func canonical(affirmed: Bool) -> (DependsOnRule, Bool) {
        holds ? (opposite, !affirmed) : (self, affirmed)
    }
}
