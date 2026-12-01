@testable import ComposeDependsOnClaimKit
import Testing

/// Answer sets written by agents that saw neither the code nor the probes. Set 2 was measured before any change it
/// could prompt (0 of 30 correct flagged, 2 of 10 wrong caught); sets 1 and 2 then guided recall fixes. Set 3 was
/// written after those fixes and measured once, with no change after it.
@Suite("Blind answer sets")
struct BlindTests {
    func check(_ correct: [String], _ wrong: [(text: String, mistake: String)], _ other: [String],
               context: String) -> (flagged: Int, caught: Int, read: Int) {
        let flagged = correct.filter { !checker.check($0, context: context).flagged.isEmpty }.count
        let caught = wrong.filter { !checker.check($0.text, context: context).flagged.isEmpty }.count
        let read = other.filter { !checker.check($0, context: context).findings.isEmpty }.count
        return (flagged, caught, read)
    }

    @Test func set1() {
        let result = check(BlindSet1.correct, BlindSet1.wrong, BlindSet1.other, context: BlindSet1.context)
        #expect(BlindSet1.correct.count == 40 && BlindSet1.other.count == 12)
        #expect(result.flagged == 0 && result.read == 0)
        // Missed: "Swarm honours `condition: service_healthy`" (sentences about Swarm are not read).
        #expect(result.caught == 9)
    }

    @Test func set2() {
        let result = check(BlindSet2.correct, BlindSet2.wrong, BlindSet2.other, context: BlindSet2.context)
        #expect(BlindSet2.correct.count == 30)
        #expect(result.flagged == 0)
        // Missed: "`service_started` waits until the API answers requests" (readiness is ComposeClaimKit's), and
        // "`api` won't start without the debug profile" (what a command starts is ComposeProfileClaimKit's).
        #expect(result.caught == 8)
    }

    @Test func set3() {
        let result = check(BlindSet3.correct, BlindSet3.wrong, BlindSet3.other, context: BlindSet3.context)
        #expect(BlindSet3.correct.count == 40)
        #expect(result.flagged == 0)
        #expect(result.caught == 5)
    }
}
