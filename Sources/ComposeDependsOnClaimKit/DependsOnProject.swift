import Foundation

/// What a dependent service waits for before compose starts it.
public enum DependencyCondition: String, Sendable, Hashable, CaseIterable {
    case started = "service_started"
    case healthy = "service_healthy"
    case completed = "service_completed_successfully"

    /// What the dependency has to do first, in words.
    var phrase: String {
        switch self {
        case .started: "start"
        case .healthy: "pass its healthcheck"
        case .completed: "exit with code 0"
        }
    }
}

/// One entry under a service's `depends_on`.
public struct Dependency: Sendable, Hashable {
    /// The service depended on.
    public let service: String
    public let condition: DependencyCondition
    /// `required: false` makes compose only warn when the dependency is not started or fails.
    public let required: Bool
    /// `restart: true`: `docker compose restart` of the dependency restarts this service too.
    public let restart: Bool
    /// The line of the file the entry is on.
    public let line: Int
}

/// A service and what it waits for.
public struct DependentService: Sendable, Hashable {
    public let name: String
    public let line: Int
    public let dependencies: [Dependency]
    /// Services this one also starts after: `links`, `volumes_from`, `network_mode: service:`.
    let ordering: [String]
}

/// The parts of a compose file that decide start and stop order, and the problems compose refuses it for.
public struct DependsOnProject: Sendable, Hashable {
    public let services: [DependentService]
    /// What compose refuses in the file's `depends_on` sections, cycles included.
    public let problems: [DependsOnProblemFinding]

    /// Reads a compose file; `nil` when it is not one this reader follows.
    public static func read(_ source: String) -> DependsOnProject? {
        ProjectReader.read(source)
    }

    public func service(named name: String) -> DependentService? {
        services.first { $0.name == name }
    }

    /// The entry by which `dependent` waits for `dependency`, if the file has one.
    public func dependency(of dependent: String, on dependency: String) -> Dependency? {
        service(named: dependent)?.dependencies.first { $0.service == dependency }
    }

    /// Any service waits for another.
    public var hasDependencies: Bool {
        services.contains { !$0.dependencies.isEmpty }
    }

    static func looksLikeCompose(_ text: String) -> Bool {
        text.components(separatedBy: "\n").contains { $0.hasPrefix("services:") }
    }
}
