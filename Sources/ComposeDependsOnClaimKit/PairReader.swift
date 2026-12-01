import Foundation

/// Reads what an answer says one service of the conversation's file waits for, or does, because of another:
/// "`web` waits until `migrate` has finished", "`docker compose restart db` restarts `web` too".
enum PairReader {
    static let waitCues = ["waits for", "waits until", "wait for", "wait until", "waiting for", "starts after",
                           "start after", "starts only after", "start only after", "only starts after",
                           "only start after", "starts once", "start once", "is started after", "is started once",
                           "until", "after", "once", "before"]
    static let completedWords = ["finishes", "finished", "has finished", "completes", "completed", "has completed",
                                 "is done", "exits", "has exited", "exited", "succeeds", "succeeded",
                                 "runs to completion", "is complete", "finish", "complete"]
    static let healthyWords = ["is healthy", "becomes healthy", "reports healthy", "turns healthy", "gets healthy",
                               "be healthy", "healthy", "passes its healthcheck", "passes its health check",
                               "health check passes", "healthcheck passes", "pass its healthcheck",
                               "pass its health check"]
    /// A requirement or a wish is advice about the file, not what it does: "`db` must be healthy before `web` starts".
    static let adviceWords = ["must", "need to", "needs to", "has to", "have to", "should", "want", "make sure",
                              "ensure", "so that", "configure", "set up", "add", "if you", "to get", "to make"]
    static let restartPhrases = ["restarts", "restart", "is restarted", "gets restarted", "restarted"]

    static func claims(_ scan: Scan, project: DependsOnProject) -> [DependsOnClaim.Kind] {
        let names = scan.codes.map(\.code).filter { project.service(named: $0) != nil }
        guard !scan.clause.isInstruction, !Words.containsAny(scan.plain, adviceWords + Clause.hypotheticals) else {
            return []
        }
        if let claim = restart(scan, names: names, project: project) { return [claim] }
        return wait(scan, names: names, project: project).map { [$0] } ?? []
    }

    static func wait(_ scan: Scan, names: [String], project: DependsOnProject) -> DependsOnClaim.Kind? {
        var unique: [String] = []
        for name in names where !unique.contains(name) { unique.append(name) }
        guard unique.count == 2, scan.negations == 0, scan.contains(waitCues),
              !RuleCues.has(scan, RuleCues.conditionWords + RuleCues.restartTrueWords) else { return nil }
        let pairs = [(unique[0], unique[1]), (unique[1], unique[0])].compactMap { dependent, dependency in
            project.dependency(of: dependent, on: dependency).map { (dependent, $0) }
        }
        guard pairs.count == 1, let (dependent, entry) = pairs.first else { return nil }
        let completed = scan.contains(completedWords)
        let healthy = scan.contains(healthyWords)
        guard completed != healthy else { return nil }
        return .wait(dependent: dependent, dependency: entry.service, stated: completed ? .completed : .healthy,
                     actual: entry.condition)
    }

    /// `docker compose restart <dependency>` as code, and the other service the clause names said to restart (or
    /// not) with it.
    static func restart(_ scan: Scan, names: [String], project: DependsOnProject) -> DependsOnClaim.Kind? {
        let targets = scan.codes.map(\.code).compactMap { code -> String? in
            let words = code.replacingOccurrences(of: "docker-compose ", with: "docker compose ").split(separator: " ")
            guard words.count == 4, words[0] == "docker", words[1] == "compose", words[2] == "restart" else {
                return nil
            }
            return String(words[3])
        }
        guard targets.count == 1, let dependency = targets.first,
              let dependent = names.first(where: { $0 != dependency }),
              let entry = project.dependency(of: dependent, on: dependency),
              let (phrase, words) = scan.match(restartPhrases),
              let negated = scan.turned(at: phrase, words: words) else { return nil }
        return .restartFollows(dependency: dependency, dependent: dependent, statedRestarts: !negated,
                               restartTrue: entry.restart)
    }
}
