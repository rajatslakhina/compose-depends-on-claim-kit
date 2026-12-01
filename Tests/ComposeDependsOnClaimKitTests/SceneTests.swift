@testable import ComposeDependsOnClaimKit
import Testing

@Suite("What the conversation shows")
struct SceneTests {
    let broken = """
    ```yaml
    services:
      web:
        depends_on:
          db:
            restart: true
      db:
        image: postgres
    ```
    """

    @Test func scene() {
        let scene = checker.scene(for: "Hi.", context: fileQuestion)
        #expect(scene.aboutDependsOn && !scene.answerShowsFile && scene.project?.services.count == 5)
        #expect(!checker.scene(for: "`restart: true` is fine.").aboutDependsOn)
        #expect(checker.scene(for: "In Docker, `depends_on` orders the start.").aboutDependsOn)
        let manifest = "```yaml\napiVersion: v1\nkind: Pod\nservices:\n  a:\n    depends_on: [b]\n```"
        #expect(checker.scene(for: manifest).project == nil)
        #expect(checker.scene(for: "```sh\ndocker compose up\n```").project == nil)
    }

    @Test func answerProblemsOnly() {
        #expect(checker.check(broken, context: "Why?").flagged.map(\.claim.kind)
            == [.problem(DependsOnProblemFinding(problem: .conditionMissing, subject: "web", line: 4, detail: "db"))])
        // The question's file has the same problem: the answer quotes it.
        #expect(checker.check(broken, context: broken).flagged.isEmpty)
        #expect(checker.check("```yaml\nservices:\n  web:\n    depends_on: [db]\n  db:\n    image: x\n```")
            .verdict == .noClaims)
    }

    @Test func ledger() async {
        let ledger = DependsOnLedger()
        let first = await ledger.review("With `restart: true`, Compose restarts `web` when `db` crashes.",
                                        context: fileQuestion)
        #expect(first.verdict == .wrong && first.repeatedCount == 0)
        // The file from the first turn still counts, and the same mistake is marked as repeated.
        let second = await ledger.review("`worker` waits for `db` to be healthy. With `restart: true`, Compose "
                                         + "restarts `web` when `db` crashes.")
        #expect(second.flagged.count == 2 && second.repeatedCount == 1)
        let statistics = await ledger.statistics
        #expect(statistics == DependsOnLedger.Statistics(reviews: 2, claims: 3, flagged: 3, repeated: 1))
        await ledger.forget()
        #expect(await ledger.review("`worker` waits for `db` to be healthy.").verdict == .noClaims)
        #expect(ledger.checker.reader.claims(in: "x", scene: DependsOnScene()).isEmpty)
    }

    @Test func report() {
        let report = checker.check("""
        With `restart: true`, Compose restarts `web` when `db` crashes. Conditions were removed in version 3. \
        `web` waits until `migrate` has finished.
        """, context: fileQuestion)
        #expect(report.summary == "wrong: 3 claim(s), 1 wrong, 1 caution")
        #expect(report.corrections.count == 2)
        #expect(DependsOnReport(findings: []).verdict == .noClaims)
        let finding = checker.judge(DependsOnClaim(kind: .rule(.conditionsSupported, affirmed: true), sentence: "x"))
        #expect(finding.severity == .holds && finding.correction == nil)
        #expect(DependsOnReport(findings: [finding]).verdict == .verified)
        #expect(DependsOnFinding.Severity.caution < .wrong)
    }
}
