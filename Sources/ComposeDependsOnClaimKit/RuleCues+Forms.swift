/// Cues about the forms of `depends_on`: one-shot dependencies, the short and the long form, file versions.
extension RuleCues {
    // MARK: One-shot dependencies run on every up

    static let oneShotWords = ["service_completed_successfully", "one-shot", "one shot", "oneshot", "migration",
                               "migrations", "migrate", "seed", "seeding", "init job", "job"]
    static let laterRunWords = ["up", "later runs", "later run", "subsequent", "next run", "again", "first", "every",
                                "each"]
    static let runsOncePhrases = [
        "skips", "skip", "skip it", "skips it", "is skipped", "gets skipped", "only runs on the first",
        "only runs once", "runs only once", "only runs the first time", "runs once", "only the first time",
        "remembers", "marks it done", "marks it as done"
    ]
    static let runsAgainPhrases = [
        "runs again", "run again", "reruns", "re-runs", "is run again", "runs every time", "runs on every",
        "runs each time", "every time you run", "each time you run", "won't run again", "doesn't run again",
        "does not run again", "isn't run again", "never runs again", "is not rerun", "isn't rerun",
        "will not run again"
    ]
    static func oneShotTopic(_ scan: Scan) -> Bool {
        (scan.context.namesOneShot || has(scan, oneShotWords)) && has(scan, laterRunWords)
    }

    static let oneShotCues: [RuleCue] = [
        RuleCue(rule: .oneShotRunsOnce, topic: oneShotTopic, phrases: runsOncePhrases,
                excludes: ["--no-deps", "no-deps", "profile", "restart: always", "restart: on-failure"]),
        RuleCue(rule: .oneShotRunsEveryUp, topic: oneShotTopic, phrases: runsAgainPhrases,
                excludes: ["--no-deps", "no-deps", "profile", "restart: always", "restart: on-failure"])
    ]

    // MARK: The short form ignores healthchecks

    static let shortSyntaxWords = shortFormWords + ["depends_on: [", "without a condition", "without condition",
                                                    "plain depends_on", "bare depends_on", "simple syntax",
                                                    "simple form"]
    static let healthWords = ["healthcheck", "health check", "healthy", "health"]
    static let waitsForPhrases = ["waits for", "waits until", "wait for", "wait until", "waits on", "respects",
                                  "honours", "honors", "uses the healthcheck", "already waits"]
    static let startOnlyPhrases = ["ignores the healthcheck", "ignores the health check", "ignores health",
                                   "only waits for the container to start", "only waits for the container",
                                   "only for the container"]

    static let shortFormCues: [RuleCue] = [
        RuleCue(rule: .shortFormWaitsForHealth, topic: { has($0, shortSyntaxWords) && has($0, healthWords) },
                phrases: waitsForPhrases, excludes: comparisons + conditionWords),
        RuleCue(rule: .shortFormWaitsForStart, topic: { has($0, shortSyntaxWords) && has($0, healthWords) },
                phrases: startOnlyPhrases, excludes: comparisons + conditionWords)
    ]

    // MARK: The long form's condition

    static let longFormWords = ["long form", "long-form", "long syntax", "long-syntax", "mapping form", "map form",
                                "long version", "extended form", "expanded form", "long format"]
    static let optionalConditionPhrases = [
        "condition is optional", "condition can be omitted", "condition can be left out", "condition may be omitted",
        "can omit condition", "can omit the condition", "can leave out condition", "can leave out the condition",
        "can leave condition out", "can leave the condition out", "can skip condition", "can skip the condition",
        "condition defaults to", "defaults to service_started", "default condition is", "without a condition",
        "without condition", "without the condition"
    ]
    static let unrequiredConditionPhrases = ["condition is not required", "condition isn't required",
                                             "condition isn't mandatory", "condition is not mandatory",
                                             "don't need a condition", "doesn't need a condition",
                                             "don't need condition", "doesn't need condition"]
    static let requiredConditionPhrases = [
        "condition is required", "condition is mandatory", "requires a condition", "requires condition",
        "requires the condition", "needs a condition", "needs condition", "needs the condition",
        "must have a condition", "must include condition", "must include a condition", "must set condition",
        "must specify condition", "must specify a condition", "condition must be set", "condition must be present",
        "condition must be given", "has to have a condition"
    ]
    static let shortFormWords = ["short form", "short-form", "short syntax", "list form", "list syntax", "plain list"]
    /// Only a clause that names the long form: "the condition is optional" alone may mean the short form.
    static func longFormTopic(_ scan: Scan) -> Bool {
        has(scan, longFormWords)
    }

    static let longFormCues: [RuleCue] = [
        RuleCue(rule: .longFormConditionOptional, topic: longFormTopic, phrases: optionalConditionPhrases,
                excludes: shortFormWords + optionalWords),
        RuleCue(rule: .longFormConditionOptional, topic: longFormTopic, phrases: unrequiredConditionPhrases,
                excludes: shortFormWords + optionalWords, ownNegation: true),
        RuleCue(rule: .longFormNeedsCondition, topic: longFormTopic, phrases: requiredConditionPhrases,
                excludes: shortFormWords + optionalWords)
    ]

    // MARK: Conditions and file versions

    static let versionWords = ["version 3", "version: '3", "version: \"3", "version: 3", "v3 file", "v3 format",
                               "3.x", "version 3.x", "file format 3", "format version 3", "compose file 3",
                               "compose file version 3", "3.7", "3.8", "3.9", "version: \"2", "version: '2",
                               "version: 2", "2.x format", "2.x file format", "file format 2", "format 2"]
    static let removedPhrases = [
        "was removed", "were removed", "removed in", "got removed", "dropped in", "was dropped", "were dropped",
        "deprecated", "unsupported", "only works in version 2", "only work in version 2", "only in version 2",
        "only version 2", "only in the 2.x format", "requires version 2", "need version 2", "needs version 2",
        "have to use version 2", "must use version 2", "downgrade to version 2", "must declare", "has to declare",
        "have to declare", "need to declare", "needs to declare", "only accepts", "only works with", "only work with"
    ]
    static let unsupportedPhrases = [
        "isn't supported", "is not supported", "aren't supported", "are not supported", "not supported",
        "no longer supported", "doesn't support", "does not support", "don't work", "doesn't work",
        "does not work", "can't use", "cannot use", "won't work", "no longer works", "isn't available",
        "is not available", "aren't available"
    ]
    static let supportedPhrases = [
        "came back", "is back", "are back", "was restored", "were restored", "brought back", "supported again",
        "work again", "works again", "work in any version", "works in any version", "work regardless",
        "works regardless", "version is obsolete", "is obsolete", "obsolete", "ignores the version",
        "ignores version", "accepts conditions", "are supported", "is supported", "work fine", "works fine"
    ]
    static func versionTopic(_ scan: Scan) -> Bool {
        has(scan, conditionWords) && has(scan, versionWords)
    }

    static let versionCues: [RuleCue] = [
        RuleCue(rule: .conditionsUnsupported, topic: versionTopic, phrases: removedPhrases, excludes: ["swarm"]),
        RuleCue(rule: .conditionsUnsupported, topic: versionTopic, phrases: unsupportedPhrases, excludes: ["swarm"],
                ownNegation: true),
        RuleCue(rule: .conditionsSupported, topic: versionTopic, phrases: supportedPhrases, excludes: ["swarm"])
    ]
}
