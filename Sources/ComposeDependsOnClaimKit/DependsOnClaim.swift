/// One thing an answer says, or shows in a compose file, about `depends_on`.
public struct DependsOnClaim: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        /// A general statement, stated as so (`affirmed`) or as not so.
        case rule(DependsOnRule, affirmed: Bool)
        /// "`web` waits until `migrate` has finished": what a dependent is said to wait for, and what its
        /// `depends_on` entry in the conversation's file waits for.
        case wait(dependent: String, dependency: String, stated: DependencyCondition, actual: DependencyCondition)
        /// "`docker compose restart db` restarts `web` too": whether the dependent is said to restart with its
        /// dependency, and whether its entry has `restart: true`.
        case restartFollows(dependency: String, dependent: String, statedRestarts: Bool, restartTrue: Bool)
        /// A problem in the answer's own compose file.
        case problem(DependsOnProblemFinding)
    }

    public let kind: Kind
    /// The sentence the claim was read from, or the file line it rests on.
    public let sentence: String

    public init(kind: Kind, sentence: String) {
        self.kind = kind
        self.sentence = sentence
    }

    /// What makes a later claim the same mistake: the line number of a file problem does not.
    var repeatKey: String {
        switch kind {
        case let .rule(rule, affirmed): "rule:\(rule.rawValue):\(affirmed)"
        case let .wait(dependent, dependency, stated, _): "wait:\(dependent):\(dependency):\(stated.rawValue)"
        case let .restartFollows(dependency, dependent, stated, _): "restart:\(dependency):\(dependent):\(stated)"
        case let .problem(finding): "problem:\(finding.problem.rawValue):\(finding.subject):\(finding.detail)"
        }
    }
}

/// What one claim came to.
public struct DependsOnFinding: Sendable, Hashable {
    public enum Severity: Int, Sendable, Hashable, Comparable {
        case holds
        /// Right for some setups only; worth a second look.
        case caution
        case wrong

        public static func < (lhs: Severity, rhs: Severity) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    public let claim: DependsOnClaim
    public let severity: Severity
    /// What is so instead, for a flagged claim.
    public let correction: String?
    /// The same mistake was flagged earlier in the conversation.
    public internal(set) var isRepeated = false

    public init(claim: DependsOnClaim, severity: Severity, correction: String?) {
        self.claim = claim
        self.severity = severity
        self.correction = correction
    }
}

/// Everything one answer's `depends_on` claims came to.
public struct DependsOnReport: Sendable, Hashable {
    public enum Verdict: String, Sendable, Hashable, CaseIterable {
        /// Nothing said about `depends_on` that could be checked.
        case noClaims
        /// Every claim holds.
        case verified
        /// Nothing wrong, but something needs a second look.
        case caution
        /// At least one claim or file line is wrong.
        case wrong
    }

    public let findings: [DependsOnFinding]
    public let verdict: Verdict

    public init(findings: [DependsOnFinding]) {
        self.findings = findings
        verdict = switch findings.map(\.severity).max() {
        case nil: .noClaims
        case .holds?: .verified
        case .caution?: .caution
        case .wrong?: .wrong
        }
    }

    /// The findings that need a correction or a second look.
    public var flagged: [DependsOnFinding] {
        findings.filter { $0.severity >= .caution }
    }

    /// Flagged findings that were already flagged earlier in the conversation.
    public var repeatedCount: Int {
        flagged.filter(\.isRepeated).count
    }

    /// One sentence per flagged finding.
    public var corrections: [String] {
        flagged.compactMap(\.correction)
    }

    public var summary: String {
        let wrong = findings.filter { $0.severity == .wrong }.count
        let caution = findings.filter { $0.severity == .caution }.count
        return "\(verdict.rawValue): \(findings.count) claim(s), \(wrong) wrong, \(caution) caution"
    }
}
