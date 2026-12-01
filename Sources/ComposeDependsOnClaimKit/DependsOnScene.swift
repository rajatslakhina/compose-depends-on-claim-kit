/// What the conversation shows that decides what its services wait for: the last compose file.
public struct DependsOnScene: Sendable, Hashable {
    /// The last compose file shown.
    public internal(set) var project: DependsOnProject?
    /// The conversation is about `depends_on` at all.
    public internal(set) var aboutDependsOn = false
    /// The answer shows a compose file of its own.
    public internal(set) var answerShowsFile = false
    /// Problems in the answer's own last compose file, without those the question's file already has (an answer
    /// quotes the broken file to explain it).
    var answerProblems: [DependsOnProblemFinding] = []

    public init() {}
}

enum SceneReader {
    /// A fenced block that is a compose file: it has a top-level `services:` and none of the keys of Kubernetes
    /// manifests or CI workflows.
    static func isCompose(_ block: AnswerBlock) -> Bool {
        guard case .code = block.kind else { return false }
        let foreign = ["apiVersion:", "kind:", "jobs:", "on:", "steps:"]
        let topLevel = block.lines.filter { $0.first.map { !$0.isWhitespace } == true }
        return !topLevel.contains { line in foreign.contains { line.hasPrefix($0) } }
            && DependsOnProject.looksLikeCompose(block.text)
    }

    static let dockerWords = ["docker", "compose", "container", "containers", "docker-compose"]
    static let dependsWords = ["depends_on", "depends on", "service_healthy", "service_completed_successfully",
                               "service_started", "startup order", "start order", "shutdown order", "required: false",
                               "restart: true"]

    static func read(answer: String, context: String, earlier: DependsOnScene?) -> DependsOnScene {
        let projects = { (text: String) -> [DependsOnProject] in
            AnswerBlocks.split(text).filter(isCompose).compactMap { DependsOnProject.read($0.text) }
        }
        let answerProjects = projects(answer)
        let contextProjects = projects(context)
        var scene = DependsOnScene()
        scene.answerShowsFile = !answerProjects.isEmpty
        scene.project = (contextProjects + answerProjects).last ?? earlier?.project
        let shown = Set(contextProjects.flatMap(\.problems).map { "\($0.problem):\($0.subject):\($0.detail)" })
        scene.answerProblems = (answerProjects.last?.problems ?? []).filter {
            !shown.contains("\($0.problem):\($0.subject):\($0.detail)")
        }
        let folded = Sentences.plain(answer + "\n" + context)
        let docker = !(answerProjects + contextProjects).isEmpty || Words.containsAny(folded, dockerWords)
        let depends = scene.project?.hasDependencies == true || Words.containsAny(folded, dependsWords)
        scene.aboutDependsOn = earlier?.aboutDependsOn == true || docker && depends
        return scene
    }
}
