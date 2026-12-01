/// Judges claims: rules against what compose does, what a dependent is said to wait for against its entry in the
/// conversation's file, file problems by what compose does with them.
struct DependsOnEvaluator {
    func judge(_ claim: DependsOnClaim) -> DependsOnFinding {
        let holds: Bool
        switch claim.kind {
        case let .rule(rule, affirmed):
            holds = affirmed == rule.holds
            if !holds, rule.isCaveat {
                return DependsOnFinding(claim: claim, severity: .caution, correction: Wording.correction(claim.kind))
            }
        case let .wait(_, _, stated, actual):
            holds = stated == actual
        case let .restartFollows(_, _, stated, restartTrue):
            holds = stated == restartTrue
        case let .problem(finding):
            return DependsOnFinding(claim: claim, severity: .wrong, correction: Wording.problem(finding))
        }
        return DependsOnFinding(claim: claim, severity: holds ? .holds : .wrong,
                                correction: holds ? nil : Wording.correction(claim.kind))
    }
}

/// Reads an answer's claims about `depends_on` and judges each against what Docker Compose does and the compose
/// file the conversation shows.
public struct DependsOnClaimChecker: Sendable {
    public let reader: DependsOnClaimReader

    public init() {
        reader = DependsOnClaimReader()
    }

    /// What the answer and its context (the question, earlier turns) show.
    public func scene(for text: String, context: String = "") -> DependsOnScene {
        SceneReader.read(answer: text, context: context, earlier: nil)
    }

    public func claims(in text: String, context: String = "") -> [DependsOnClaim] {
        reader.claims(in: text, scene: scene(for: text, context: context))
    }

    public func judge(_ claim: DependsOnClaim) -> DependsOnFinding {
        DependsOnEvaluator().judge(claim)
    }

    public func check(_ text: String, context: String = "") -> DependsOnReport {
        check(text, context: context, earlier: nil).report
    }

    /// The problems compose refuses a compose file for in its `depends_on` sections, cycles included; `nil` when the
    /// text is not a compose file this reader follows.
    public func problems(in composeFile: String) -> [DependsOnProblemFinding]? {
        DependsOnProject.read(composeFile)?.problems
    }

    func check(_ text: String, context: String,
               earlier: DependsOnScene?) -> (report: DependsOnReport, scene: DependsOnScene) {
        let scene = SceneReader.read(answer: text, context: context, earlier: earlier)
        let findings = reader.claims(in: text, scene: scene).map(DependsOnEvaluator().judge)
        return (DependsOnReport(findings: findings), scene)
    }
}

/// Checks the answers of one conversation in turn: a compose file shown in an earlier answer still counts for a
/// later one, and a mistake stated again after it was flagged is marked as repeated.
public actor DependsOnLedger {
    public struct Statistics: Sendable, Hashable {
        public var reviews = 0
        public var claims = 0
        public var flagged = 0
        public var repeated = 0
    }

    public nonisolated let checker: DependsOnClaimChecker
    public private(set) var statistics = Statistics()
    private var scene: DependsOnScene?
    private var flaggedBefore: Set<String> = []

    public init(checker: DependsOnClaimChecker = DependsOnClaimChecker()) {
        self.checker = checker
    }

    public func review(_ text: String, context: String = "") -> DependsOnReport {
        let (report, scene) = checker.check(text, context: context, earlier: scene)
        self.scene = scene
        let findings = report.findings.map { finding in
            var marked = finding
            if finding.severity >= .caution, flaggedBefore.contains(finding.claim.repeatKey) {
                marked.isRepeated = true
            }
            return marked
        }
        let marked = DependsOnReport(findings: findings)
        flaggedBefore.formUnion(marked.flagged.map(\.claim.repeatKey))
        statistics.reviews += 1
        statistics.claims += marked.findings.count
        statistics.flagged += marked.flagged.count
        statistics.repeated += marked.repeatedCount
        return marked
    }

    /// Starts a new conversation.
    public func forget() {
        scene = nil
        flaggedBefore = []
    }
}
