@testable import ComposeDependsOnClaimKit
import Testing

@Suite("Reading depends_on")
struct ProjectTests {
    @Test func model() throws {
        let project = try #require(DependsOnProject.read("""
        services:
          web:
            depends_on:
              db:
                condition: service_healthy
                restart: true
                required: false
              cache:
                condition: service_completed_successfully
                restart: "yes"
          cache:
            image: redis
          db:
            image: postgres
          plain:
            image: alpine
            depends_on:
        """))
        let entry = try #require(project.dependency(of: "web", on: "db"))
        #expect(entry.condition == .healthy && entry.restart && !entry.required && entry.line == 4)
        #expect(project.dependency(of: "web", on: "cache")?.restart == false)
        #expect(project.dependency(of: "db", on: "web") == nil)
        #expect(project.dependency(of: "nobody", on: "web") == nil)
        #expect(project.hasDependencies)
        #expect(project.problems.isEmpty)
        #expect(project.service(named: "plain")?.dependencies.isEmpty == true)
        #expect(DependsOnProject.read("services:\n  a:\n    image: x\n")?.hasDependencies == false)
        #expect(DependsOnProject.read("not: compose") == nil)
        #expect(DependsOnProject.read("services:\n  a: &x\n") == nil)
        #expect(DependsOnProject.read("services: []\n") == nil)
        #expect(checker.problems(in: "services:\n  a:\n    depends_on: b\n")?.map(\.problem) == [.dependsOnNotList])
    }

    @Test func orderingAndCycles() throws {
        let project = try #require(DependsOnProject.read("""
        services:
          a:
            links: ["b:alias"]
          b:
            volumes_from: ["c:ro", "container:other"]
          c:
            network_mode: "service:a"
          d:
            network_mode: host
            depends_on: [e]
          e:
            depends_on: [d, ghost]
        """))
        #expect(project.service(named: "a")?.ordering == ["b"])
        #expect(project.service(named: "b")?.ordering == ["c"])
        #expect(project.service(named: "d")?.ordering == [])
        #expect(project.problems.map(\.detail) == ["a -> b -> c -> a", "d -> e -> d"])
        #expect(project.problems.map(\.subject) == ["a", "d"])
        #expect(project.problems.map(\.line) == [2, 8])
    }

    @Test func problemsCarryWhereAndWhat() throws {
        let project = try #require(DependsOnProject.read("""
        services:
          web:
            depends_on:
              db:
                condition: [service_healthy]
              cache: service_healthy
              queue:
              mail:
                condition: service_started
                required: yes
              log:
                condition: service_started
                restart: 3
              queue2:
                condition: service_started
                required: [false]
        """))
        #expect(project.problems.map(\.problem)
            == [.invalidCondition, .dependencyNotMapping, .dependencyNotMapping, .invalidFlag, .invalidFlag, .invalidFlag])
        #expect(project.problems.map(\.detail)
            == ["not a string", "cache: service_healthy", "queue", "required: yes", "restart: 3", "required: "])
        #expect(project.problems.map(\.line) == [5, 6, 7, 10, 13, 16])
        #expect(ProjectReader.cycle(from: "x", edges: [:]) == nil)
        let list = try #require(DependsOnProject.read("""
        services:
          web:
            depends_on:
              - true
              -
              - db
              - db
        """))
        #expect(list.problems.map(\.detail) == ["true", "an empty item", "db"])
    }
}
