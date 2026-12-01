/// Something in a compose file's `depends_on` that Docker Compose 2.32.4 refuses, as the compose spec's schema does.
/// A dependency on an undefined service and `service_healthy` on a service without a healthcheck are left to
/// ComposeClaimKit, which already reads them.
public enum DependsOnProblem: String, Sendable, Hashable, CaseIterable {
    /// `condition:` with a value other than `service_started`, `service_healthy`, `service_completed_successfully`
    /// (`service_ready`, `healthy`, `SERVICE_HEALTHY`, a list).
    case invalidCondition
    /// A long-form entry without `condition:` (`db: {restart: true}`): "condition is required".
    case conditionMissing
    /// A `depends_on` list item that is not a service name (`- db:` with settings under it, a number):
    /// "depends_on.0 must be a string".
    case listItemNotName
    /// A key other than `condition`, `required`, `restart` (or an `x-` extension) under a dependency
    /// (`timeout:`, `interval:`, `wait:`): "Additional property timeout is not allowed".
    case unknownDependencyKey
    /// `depends_on: db`, a plain string: "depends_on must be a list".
    case dependsOnNotList
    /// A long-form entry whose value is not a mapping (`db:`, `db: true`, `db: service_healthy`).
    case dependencyNotMapping
    /// The same service listed twice: "array items must be unique".
    case duplicateDependency
    /// `required:` that is not `true` or `false` (`yes`), or `restart:` that is a number.
    case invalidFlag
    /// Services that wait for each other, through `depends_on` or `links`: "dependency cycle detected".
    case dependencyCycle
}

/// One problem and where it is.
public struct DependsOnProblemFinding: Sendable, Hashable {
    public let problem: DependsOnProblem
    /// The service whose `depends_on` holds the problem (the first service of a cycle).
    public let subject: String
    /// The line of the file the problem is on.
    public let line: Int
    /// What the problem is about: the value, the key, the cycle.
    public let detail: String

    public init(problem: DependsOnProblem, subject: String, line: Int, detail: String) {
        self.problem = problem
        self.subject = subject
        self.line = line
        self.detail = detail
    }
}
