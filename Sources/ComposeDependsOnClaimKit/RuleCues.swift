/// The words that state each rule. A clause states a rule when the cue's topic is there, one of its phrases is there
/// in prose, and the clause holds no other negation than one just before the phrase (or, for a phrase that carries
/// its own, inside it), which turns the statement round.
struct RuleCue: Sendable {
    let rule: DependsOnRule
    let topic: @Sendable (Scan) -> Bool
    let phrases: [String]
    /// Words in the clause that make it state nothing for this cue.
    var excludes: [String] = []
    /// The phrases carry their own negation ("isn't defined"): only a negation before them turns them.
    var ownNegation = false
}

enum RuleCues {
    static let all: [RuleCue] = startupCues + failureCues + restartCues + optionalCues + stopCues + oneShotCues
        + shortFormCues + longFormCues + versionCues

    /// Whether any of the words occurs in the clause, code included.
    static func has(_ scan: Scan, _ words: [String]) -> Bool {
        scan.anyPosition(of: words) != nil
    }

    static let comparisons = ["instead of", "rather than", "unlike", "as opposed to", "whereas", "compared to",
                              "unless", "except"]
    static let conditionWords = ["condition", "conditions", "service_healthy", "service_completed_successfully",
                                 "service_started"]
    static let dependsWords = ["depends_on", "depends on", "dependency", "dependencies", "dependent", "dependents"]
    static let optionalWords = ["required: false", "required:false", "required false", "optional dependency",
                                "optional dependencies"]
    static let restartTrueWords = ["restart: true", "restart:true", "restart true"]

    // MARK: A condition gates the start only

    static let laterWords = ["later", "afterwards", "after startup", "after it started", "after it has started",
                             "after it starts", "at runtime", "while running", "while it's running",
                             "becomes unhealthy",
                             "goes unhealthy", "turns unhealthy", "ever becomes", "at any point", "at any time",
                             "whenever", "from then on"]
    static let watchPhrases = [
        "restarts the dependent", "restarts dependent", "restarts the dependents", "restarts the services that depend",
        "restarts the app", "restarts your app", "stops the dependent", "stops dependent", "stops the dependents",
        "stops the services that depend", "stops the app", "stops your app", "keeps watching", "keeps checking",
        "keeps monitoring", "keeps polling", "continuously checks", "continuously monitors", "takes down the app",
        "brings down the app", "takes the app down", "brings the app down"
    ]
    static let startupOnlyPhrases = [
        "only at startup", "only at start", "only on startup", "only during startup", "only when starting",
        "only when it starts", "only when the service starts", "only gates startup", "only gates the start",
        "only applies at startup", "only applies to startup", "only matters at startup", "only checked at startup",
        "only checked once", "checked once", "only before the dependent starts", "only the first start",
        "a one-time check", "a one-off check", "only at creation"
    ]
    static let otherRestarters = ["restart: always", "restart: unless-stopped", "restart: on-failure",
                                  "restart policy", "autoheal", "liveness", "willfarrell"]

    static let startupCues: [RuleCue] = [
        RuleCue(rule: .conditionWatchesAfterStart,
                topic: { has($0, laterWords) && has($0, conditionWords + ["healthcheck", "health check", "unhealthy"])
                },
                phrases: watchPhrases, excludes: otherRestarters + comparisons),
        RuleCue(rule: .conditionOnlyAtStartup, topic: { has($0, conditionWords + ["depends_on", "depends on"]) },
                phrases: startupOnlyPhrases, excludes: ["shutdown", "shut down", "stop order", "stopping"])
    ]

    // MARK: A failed dependency stops the start

    static let failureWords = [
        "fails", "failed", "fail", "non-zero", "nonzero", "exit code 1", "exits with 1", "exits 1", "exit 1",
        "never becomes healthy", "never gets healthy", "never healthy", "stays unhealthy", "is unhealthy",
        "remains unhealthy", "never passes", "never completes", "crashes", "errors out", "exits with an error"
    ]
    static let stillStartsPhrases = [
        "still starts", "starts anyway", "still start", "start anyway", "starts regardless", "start regardless",
        "comes up anyway", "still comes up", "eventually starts", "starts after a timeout", "runs anyway",
        "still runs", "is started anyway", "gets started anyway", "starts", "start", "is started", "gets started",
        "comes up", "come up", "is never started", "never starts", "never start", "is not started", "isn't started",
        "does not start", "doesn't start", "won't start", "will not start", "never comes up"
    ]
    static let upFailsPhrases = [
        "compose up fails", "up fails", "up stops", "up aborts", "compose aborts", "compose stops with",
        "up exits with an error", "dependency failed to start", "didn't complete successfully", "reports an error",
        "prints an error", "returns an error", "up errors out"
    ]

    /// A failure and a gating condition in the clause, or a sentence that names a failing gated pair of the file.
    static func failureTopic(_ scan: Scan) -> Bool {
        scan.context.gatedFailure
            || has(scan, failureWords) && has(scan, ["service_healthy", "service_completed_successfully"])
    }

    static let failureCues: [RuleCue] = [
        RuleCue(rule: .failedDependencyStillStarts, topic: failureTopic, phrases: stillStartsPhrases,
                excludes: optionalWords + ["optional", "required"] + comparisons),
        RuleCue(rule: .failedDependencyStopsStart, topic: failureTopic, phrases: upFailsPhrases,
                excludes: optionalWords + ["optional", "required"] + comparisons)
    ]

    // MARK: restart: true

    static let crashPhrases = [
        "crashes", "crash", "dies", "exits unexpectedly", "goes down", "is killed", "gets killed",
        "restarts on its own", "restarted by docker", "restarted by the runtime", "restarted by its restart policy",
        "restarted automatically", "automatically restarted", "becomes unhealthy", "goes unhealthy", "turns unhealthy",
        "stops unexpectedly", "is oom-killed", "runs out of memory"
    ]
    static let explicitPhrases = [
        "explicit", "explicitly", "compose operation", "compose operations", "compose command", "compose commands",
        "you restart", "you run", "restarting it with compose"
    ]

    static let restartCues: [RuleCue] = [
        RuleCue(rule: .restartTrueOnCrash, topic: { has($0, restartTrueWords) }, phrases: crashPhrases,
                excludes: ["restart: always", "restart: unless-stopped", "restart: on-failure"]),
        RuleCue(rule: .restartTrueOnComposeRestart, topic: { has($0, restartTrueWords) }, phrases: explicitPhrases,
                excludes: ["restart: always", "restart: unless-stopped", "restart: on-failure"])
    ]

    // MARK: required: false

    static let permissionWords = ["lets", "let you", "allows", "allow you", "can depend on", "can reference",
                                  "can point to", "can name", "can list", "even if", "even when", "even though",
                                  "works with", "is fine", "is ok", "is okay", "skips", "just skips", "ignores",
                                  "is skipped", "is ignored", "tolerates"]
    static let undefinedPhrases = [
        "isn't defined", "is not defined", "not defined", "doesn't exist", "does not exist", "isn't in the file",
        "is not in the file", "isn't declared", "is not declared", "not declared", "missing from the file",
        "may not exist", "might not exist", "doesn't need to be defined", "does not need to be defined",
        "doesn't have to be defined", "doesn't have to exist", "does not have to exist", "isn't in the compose file",
        "not in the compose file", "left out of the file"
    ]
    static let definedPhrases = [
        "must still be defined", "still has to be defined", "still needs to be defined", "still must be defined",
        "must still exist", "still has to exist", "still needs to exist", "must be defined", "has to be defined",
        "needs to be defined", "must exist", "has to exist", "needs to exist", "still refuses an undefined",
        "still refuses a missing", "still errors on an undefined", "still fails on an undefined"
    ]
    static let optionalFailureWords = [
        "fails", "failed", "fail", "unhealthy", "non-zero", "nonzero", "is disabled", "disabled", "profile",
        "unavailable", "missing", "never becomes healthy", "never healthy", "crashes"
    ]
    static let optionalStopsPhrases = [
        "compose up fails", "up fails", "up still fails", "still fails", "up aborts", "still aborts",
        "stops with an error", "refuses to start", "errors out", "still errors"
    ]
    static let optionalWarnsPhrases = [
        "only warns", "just warns", "prints a warning", "logs a warning", "shows a warning", "with a warning", "warns",
        "starts anyway", "still starts", "starts regardless", "skips it", "skips the dependency", "skipped",
        "carries on", "continues", "goes ahead", "starts", "start", "comes up"
    ]

    static let optionalCues: [RuleCue] = [
        RuleCue(rule: .optionalAllowsUndefined, topic: { has($0, optionalWords) && has($0, permissionWords) },
                phrases: undefinedPhrases, excludes: ["refuse", "refuses", "refused", "error", "errors", "invalid",
                                                      "still"], ownNegation: true),
        RuleCue(rule: .optionalNeedsDefinition, topic: { has($0, optionalWords) }, phrases: definedPhrases),
        RuleCue(rule: .optionalFailureStopsStart, topic: { has($0, optionalWords) && has($0, optionalFailureWords) },
                phrases: optionalStopsPhrases, excludes: undefinedPhrases + ["undefined"]),
        RuleCue(rule: .optionalFailureOnlyWarns, topic: { has($0, optionalWords) && has($0, optionalFailureWords) },
                phrases: optionalWarnsPhrases, excludes: undefinedPhrases + ["undefined"])
    ]

    // MARK: Stop order

    static let stopWords = ["shutdown", "shut down", "shuts down", "shutting down", "stop order", "stopping", "stops",
                            "stop", "stopped", "teardown", "tear down", "tears down", "down", "removes", "removal",
                            "removed"]
    static let anyOrderPhrases = [
        "in any order", "in no particular order", "in random order", "in an arbitrary order", "in arbitrary order",
        "all at once", "at the same time", "simultaneously", "in parallel", "only affects startup",
        "only affects start", "only affects the start", "only controls startup", "only applies to startup",
        "only matters at startup", "only for startup", "only at startup", "ignores depends_on", "ignore depends_on",
        "in the same order they started", "in the same order", "in start order", "in startup order",
        "in the order they started", "in the order it started them", "in the order they were started",
        "the same order as startup", "the same order as start"
    ]
    static let noEffectPhrases = [
        "has no effect on", "have no effect on", "doesn't affect", "does not affect", "don't affect",
        "doesn't apply to", "does not apply to", "doesn't matter for", "isn't used for", "is not used for",
        "plays no role in", "play no role in"
    ]
    static let reversePhrases = [
        "stops dependents first", "stop dependents first", "stops the dependents first", "stop the dependents first",
        "stops dependent services first", "stop dependent services first", "reverse order", "reverse dependency order",
        "reverse of the start order", "in dependency order",
        "dependency order", "dependents first", "dependent services first", "dependent containers first",
        "before their dependencies", "before its dependencies", "before the services they depend on",
        "after their dependents", "after its dependents", "after the services that depend on"
    ]
    static let stopExcludes = conditionWords + ["healthcheck", "health check", "restart: true", "volume", "volumes",
                                                "network", "networks", "image", "images", "orphan", "orphans"]

    static let stopCues: [RuleCue] = [
        RuleCue(rule: .stopIgnoresDependencies, topic: { has($0, stopWords) && has($0, dependsWords + ["order"]) },
                phrases: anyOrderPhrases, excludes: stopExcludes),
        RuleCue(rule: .stopIgnoresDependencies, topic: { has($0, stopWords) && has($0, dependsWords) },
                phrases: noEffectPhrases, excludes: stopExcludes, ownNegation: true),
        RuleCue(rule: .stopsDependentsFirst, topic: { has($0, stopWords) && has($0, dependsWords + ["order"]) },
                phrases: reversePhrases, excludes: stopExcludes)
    ]
}
