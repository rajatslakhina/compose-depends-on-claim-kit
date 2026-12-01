@testable import ComposeDependsOnClaimKit
import Testing

@Suite("What a service of the file waits for")
struct PairTests {
    @Test func waits() {
        #expect(kinds("`web` waits until `migrate` has finished.")
            == [.wait(dependent: "web", dependency: "migrate", stated: .completed, actual: .completed)])
        #expect(kinds("Once `db` is healthy, `migrate` starts.")
            == [.wait(dependent: "migrate", dependency: "db", stated: .healthy, actual: .healthy)])
        #expect(kinds("`worker` waits for `db` to be healthy.")
            == [.wait(dependent: "worker", dependency: "db", stated: .healthy, actual: .started)])
        #expect(verdict("`web` only starts after `cache` has finished.") == .wrong)
        #expect(checker.check("`worker` waits for `db` to be healthy.", context: fileQuestion).corrections
            == ["In this file `worker` waits for `db` to start, not to pass its healthcheck: `depends_on` without a "
                + "condition only orders the start."])
    }

    @Test func waitsStayQuiet() {
        // No edge, both directions, three services, both states, a negation, advice, a named condition.
        #expect(kinds("`cache` waits until `migrate` has finished.").isEmpty)
        #expect(kinds("`web` waits until `migrate` and `db` are healthy.").isEmpty)
        #expect(kinds("`web` waits until `migrate` is healthy and has finished.").isEmpty)
        #expect(kinds("`web` doesn't wait until `migrate` has finished.").isEmpty)
        #expect(kinds("`db` must be healthy before `worker` starts.").isEmpty)
        #expect(kinds("With `condition: service_healthy`, `worker` waits until `db` is healthy.").isEmpty)
        #expect(kinds("`web` starts after `migrate`.").isEmpty)
        #expect(kinds("`web` waits until `web` has finished.").isEmpty)
        // After a change the conversation does not show.
        #expect(kinds("Now `worker` waits until `db` is healthy.").isEmpty)
        #expect(kinds("If you add a condition, `worker` waits until `db` is healthy.").isEmpty)
        let cycle = "```yaml\nservices:\n  a:\n    depends_on: [b]\n  b:\n    depends_on: [a]\n```"
        #expect(kinds("`a` waits until `b` has finished.", context: cycle).filter {
            if case .wait = $0 { return true }
            return false
        }.isEmpty)
    }

    @Test func restartFollows() {
        #expect(kinds("`docker compose restart db` restarts `web` too.")
            == [.restartFollows(dependency: "db", dependent: "web", statedRestarts: true, restartTrue: true)])
        #expect(verdict("`docker compose restart db` restarts `worker` as well.") == .wrong)
        #expect(verdict("`docker compose restart db` does not restart `worker`.") == .verified)
        #expect(verdict("`docker-compose restart db` doesn't restart `web`.") == .wrong)
        #expect(checker.check("`docker compose restart db` restarts `worker` as well.", context: fileQuestion)
            .corrections == ["`docker compose restart db` restarts only `db` here: `worker`'s entry for it has no "
                             + "`restart: true`."])
        #expect(checker.check("`docker compose restart db` does not restart `web`.", context: fileQuestion).corrections.first?.contains("with `restart: true`") == true)
        // No single target, no edge, no restart word.
        #expect(kinds("`docker compose restart` restarts `web` too.").isEmpty)
        #expect(kinds("`docker compose restart cache` restarts `db` too.").isEmpty)
        #expect(kinds("`docker compose restart db` takes a moment for `web`.").isEmpty)
    }
}
