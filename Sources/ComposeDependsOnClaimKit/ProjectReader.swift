/// Reads the `depends_on` sections of a compose file, as Docker Compose 2.32.4 validates them.
enum ProjectReader {
    static let dependencyKeys: Set<String> = ["condition", "required", "restart"]
    static let booleans = ["true": true, "True": true, "TRUE": true, "false": false, "False": false, "FALSE": false]

    static func read(_ source: String) -> DependsOnProject? {
        guard DependsOnProject.looksLikeCompose(source), let root = try? ComposeYAML.parse(source),
              let entries = root["services"]?.entries else { return nil }
        var services: [DependentService] = []
        var problems: [DependsOnProblemFinding] = []
        for entry in entries {
            let (dependencies, found) = dependencies(of: entry)
            problems += found
            services.append(DependentService(name: entry.key, line: entry.line, dependencies: dependencies,
                                             ordering: ordering(entry.value)))
        }
        return DependsOnProject(services: services, problems: problems + cycles(services))
    }

    static func dependencies(of service: ComposeEntry) -> ([Dependency], [DependsOnProblemFinding]) {
        guard let section = service.value.entry("depends_on") else { return ([], []) }
        var dependencies: [Dependency] = []
        var problems: [DependsOnProblemFinding] = []
        func report(_ problem: DependsOnProblem, _ line: Int, _ detail: String) {
            problems.append(DependsOnProblemFinding(problem: problem, subject: service.key, line: line, detail: detail))
        }
        switch section.value {
        case let .scalar(text):
            report(.dependsOnNotList, section.line, text)
        case let .list(items):
            var seen: Set<String> = []
            for item in items {
                guard let name = item.text, isName(name) else {
                    report(.listItemNotName, section.line, item.text ?? item.entries?.first?.key ?? "an empty item")
                    continue
                }
                guard seen.insert(name).inserted else {
                    report(.duplicateDependency, section.line, name)
                    continue
                }
                dependencies.append(Dependency(service: name, condition: .started, required: true, restart: false,
                                               line: section.line))
            }
        case let .map(entries):
            for entry in entries {
                if let dependency = long(entry, report: report) { dependencies.append(dependency) }
            }
        case .null:
            break
        }
        return (dependencies, problems)
    }

    /// A YAML number or boolean is not a service name to compose.
    static func isName(_ text: String) -> Bool {
        booleans[text] == nil && Double(text) == nil
    }

    static func long(_ entry: ComposeEntry, report: (DependsOnProblem, Int, String) -> Void) -> Dependency? {
        guard let fields = entry.value.entries else {
            report(.dependencyNotMapping, entry.line, entry.value.text.map { "\(entry.key): \($0)" } ?? entry.key)
            return nil
        }
        for field in fields where !dependencyKeys.contains(field.key) && !field.key.hasPrefix("x-") {
            report(.unknownDependencyKey, field.line, "\(entry.key): \(field.key)")
        }
        guard let conditionEntry = entry.value.entry("condition") else {
            report(.conditionMissing, entry.line, entry.key)
            return nil
        }
        guard let text = conditionEntry.value.text, let condition = DependencyCondition(rawValue: text) else {
            report(.invalidCondition, conditionEntry.line, conditionEntry.value.text ?? "not a string")
            return nil
        }
        var required = true
        if let field = entry.value.entry("required") {
            guard let value = field.value.text.flatMap({ booleans[$0] }) else {
                report(.invalidFlag, field.line, "required: \(field.value.text ?? "")")
                return nil
            }
            required = value
        }
        var restart = false
        if let field = entry.value.entry("restart"), let text = field.value.text {
            // The schema takes a boolean or a string; a number is neither.
            guard Double(text) == nil else {
                report(.invalidFlag, field.line, "restart: \(text)")
                return nil
            }
            restart = booleans[text] ?? false
        }
        return Dependency(service: entry.key, condition: condition, required: required, restart: restart,
                          line: entry.line)
    }

    /// Services a service starts after without `depends_on`: compose orders `links`, `volumes_from` and
    /// `network_mode: service:` the same way, and refuses cycles through them.
    static func ordering(_ service: ComposeNode) -> [String] {
        var names = (service["links"]?.items ?? []).compactMap(\.text).map { String($0.prefix { $0 != ":" }) }
        names += (service["volumes_from"]?.items ?? []).compactMap(\.text).filter { !$0.hasPrefix("container:") }
            .map { String($0.prefix { $0 != ":" }) }
        if let mode = service["network_mode"]?.text, mode.hasPrefix("service:") {
            names.append(String(mode.dropFirst(8)))
        }
        return names
    }

    /// One problem per cycle of services that wait for each other, written from its first service in the file.
    static func cycles(_ services: [DependentService]) -> [DependsOnProblemFinding] {
        let defined = Set(services.map(\.name))
        var edges: [String: [String]] = [:]
        for service in services {
            edges[service.name] = (service.dependencies.map(\.service) + service.ordering).filter(defined.contains)
        }
        var found: [DependsOnProblemFinding] = []
        var reported: Set<Set<String>> = []
        for service in services {
            guard let path = cycle(from: service.name, edges: edges), reported.insert(Set(path)).inserted else {
                continue
            }
            found.append(DependsOnProblemFinding(problem: .dependencyCycle, subject: service.name, line: service.line,
                                                 detail: (path + [service.name]).joined(separator: " -> ")))
        }
        return found
    }

    /// A path from `start` back to itself, breadth first so the shortest cycle is the one reported.
    static func cycle(from start: String, edges: [String: [String]]) -> [String]? {
        var queue: [[String]] = [[start]]
        var visited: Set<String> = []
        while !queue.isEmpty {
            let path = queue.removeFirst()
            for next in edges[path[path.count - 1], default: []] {
                if next == start { return path }
                if visited.insert(next).inserted { queue.append(path + [next]) }
            }
        }
        return nil
    }
}
