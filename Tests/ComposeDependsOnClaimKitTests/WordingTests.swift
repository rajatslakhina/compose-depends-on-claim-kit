@testable import ComposeDependsOnClaimKit
import Testing

@Suite("Wording")
struct WordingTests {
    @Test func everyProblemIsWorded() {
        for problem in DependsOnProblem.allCases {
            let text = Wording.problem(DependsOnProblemFinding(problem: problem, subject: "web", line: 3, detail: "db"))
            #expect(text.contains("compose") || text.contains("long form"), "\(problem)")
        }
        let finding = DependsOnProblemFinding(problem: .invalidCondition, subject: "web", line: 7, detail: "healthy")
        #expect(Wording.correction(.problem(finding)).hasPrefix("`condition: healthy` in `web`'s `depends_on` (line 7)"))
    }

    @Test func everyRuleIsWorded() {
        var seen: Set<String> = []
        for rule in DependsOnRule.allCases {
            #expect(rule.opposite.opposite == rule && rule.holds != rule.opposite.holds)
            seen.insert(rule.correction)
        }
        #expect(seen.count == 10)
        #expect(DependsOnRule.allCases.filter(\.isCaveat) == [.conditionsUnsupported])
        let wrongWait = DependsOnClaim.Kind.wait(dependent: "a", dependency: "b", stated: .started, actual: .completed)
        #expect(Wording.correction(wrongWait) == "In this file `a` waits for `b` to exit with code 0, not to start.")
        #expect(DependencyCondition.allCases.map(\.phrase) == ["start", "pass its healthcheck", "exit with code 0"])
    }
}
