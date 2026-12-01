@testable import ComposeDependsOnClaimKit
import Testing

@Suite("Parity with docker compose config")
struct ParityTests {
    @Test func everyCaseMatchesCompose() {
        #expect(ParityFixture.cases.count == 50)
        for (name, file, refusal) in ParityFixture.cases {
            let problems = DependsOnProject.read(file)?.problems.map(\.problem)
            if let refusal {
                #expect(problems?.contains(refusal) == true, "\(name): expected \(refusal), read \(problems ?? [])")
            } else {
                #expect(problems == [], "\(name): compose accepts it, read \(problems ?? [])")
            }
        }
    }
}
