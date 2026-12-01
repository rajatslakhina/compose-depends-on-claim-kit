import Foundation

/// Reads what an answer says about `depends_on`: general statements, what a dependent in the conversation's file
/// waits for, whether `docker compose restart` of a dependency restarts it, and the problems of the answer's own
/// compose file.
public struct DependsOnClaimReader: Sendable {
    public init() {}

    /// Sentences about other tools that also have a `depends_on` or a start order (Terraform, Kubernetes, systemd,
    /// CI pipelines), or about Swarm, which ignores `depends_on`.
    static let elsewhere = ["terraform", "kubernetes", "k8s", "helm", "systemd", "swarm", "stack deploy",
                            "docker stack", "ansible", "github actions", "gradle", "maven", "npm", "airflow", "nomad",
                            "ecs", "task definition", "cloudformation", "pulumi", "bicep", "cdk", "makefile", "bazel",
                            "dagster", "argo", "tekton", "jenkins", "gitlab", "circleci", "unit file", "podman",
                            "init container", "initcontainers", "docker run"]

    public func claims(in text: String, scene: DependsOnScene) -> [DependsOnClaim] {
        guard scene.aboutDependsOn else { return [] }
        var claims = scene.answerProblems.map { DependsOnClaim(kind: .problem($0), sentence: "line \($0.line)") }
        for block in AnswerBlocks.split(text) where block.kind == .prose {
            for sentence in Sentences.split(Self.readable(block.lines)) where !sentence.hasSuffix("?")
                && !Words.containsAny(Sentences.plain(sentence), Self.elsewhere) {
                claims += self.claims(sentence: sentence, scene: scene)
            }
        }
        return claims
    }

    func claims(sentence: String, scene: DependsOnScene) -> [DependsOnClaim] {
        let text = Self.unquoted(sentence)
        var context = SentenceContext(sentence: text, answerShowsFile: scene.answerShowsFile)
        // After a change the conversation does not show ("Then ... starts anyway"), the file no longer says.
        if let project = scene.project, !context.afterUnshownChange {
            Self.name(in: text, project: project, into: &context)
        }
        var kinds: [DependsOnClaim.Kind] = Self.proseKeyProblems(sentence).map { .problem($0) }
        for raw in Sentences.clauses(Self.normalized(text)) {
            let scan = Scan(Clause(raw), context: context)
            var statements = rules(scan)
            if let project = scene.project, let watch = Self.watchStatement(scan, project: project),
               !statements.contains(watch) {
                statements.append(watch)
            }
            kinds += statements.filter { !Self.flipsWithFile($0, scene: scene, context: context) }
                .map { .rule($0.rule, affirmed: $0.affirmed) }
        }
        if let project = scene.project, !context.afterUnshownChange {
            for raw in Sentences.clauses(Self.withoutAsides(text)) {
                kinds += PairReader.claims(Scan(Clause(raw), context: context), project: project)
            }
        }
        return kinds.map { DependsOnClaim(kind: $0, sentence: sentence) }
    }

    /// "A failed dependency stops the start" is right only for a required entry; in a file with `required: false`
    /// entries a sentence that does not name a required gated pair may be about one of them.
    static func flipsWithFile(_ statement: Statement, scene: DependsOnScene, context: SentenceContext) -> Bool {
        statement.rule == .failedDependencyStillStarts && !context.gatedPair
            && scene.project?.services.contains { $0.dependencies.contains { !$0.required } } == true
    }

    /// What the sentence names in the file: a gated pair, a failure of it, a one-shot dependency.
    static func name(in sentence: String, project: DependsOnProject, into context: inout SentenceContext) {
        let plain = Sentences.plain(sentence)
        let named = Set(project.services.map(\.name).filter { Words.contains(plain, $0.folded) })
        let entries = project.services.filter { named.contains($0.name) }
            .flatMap { service in service.dependencies.filter { named.contains($0.service) } }
        context.gatedPair = entries.contains { $0.required && $0.condition != .started }
            && !entries.contains { !$0.required }
        context.gatedFailure = context.gatedPair && Words.containsAny(plain, RuleCues.failureWords)
        let oneShots = Set(project.services.flatMap(\.dependencies).filter { $0.condition == .completed }
            .map(\.service))
        context.namesOneShot = !named.isDisjoint(with: oneShots)
    }

    static let watchVerbs = ["stops", "restarts", "kills", "recreates", "takes down", "brings down", "stop", "restart",
                             "kill", "recreate"]

    /// "If `db` turns unhealthy later, Compose stops `web`": a dependent of the file said to be stopped or restarted
    /// (or not) after its dependency turns unhealthy.
    static func watchStatement(_ scan: Scan, project: DependsOnProject) -> Statement? {
        guard !scan.clause.isInstruction, RuleCues.has(scan, ["unhealthy"]), RuleCues.has(scan, RuleCues.laterWords),
              !Words.containsAny(scan.plain, RuleCues.otherRestarters + RuleCues.restartTrueWords),
              let (verb, words) = scan.match(watchVerbs), let negated = scan.turned(at: verb, words: words),
              let dependent = scan.codes.first(where: { $0.range.lowerBound > verb })?.code,
              let service = project.service(named: dependent) else { return nil }
        let before = Set(scan.codes.filter { $0.range.lowerBound < verb }.map(\.code))
        guard service.dependencies.contains(where: { before.contains($0.service) }) else { return nil }
        return Statement(rule: .conditionWatchesAfterStart, affirmed: !negated)
    }

    /// Keys a dependency does not take, which answers suggest for timing.
    static let timingKeys = ["timeout", "interval", "retries", "start_period", "wait", "delay", "max_wait",
                             "wait_timeout", "wait_for"]
    static let adviceVerbs = ["add", "set", "put", "use", "give", "include", "specify", "supports", "takes", "accepts"]
    static let mistakeWords = ["refuses", "refused", "invalid", "error", "not allowed", "unknown", "wrong", "mistake",
                               "instead", "rejects", "fails"]

    /// "Add `timeout: 60s` under `db` in `web`'s `depends_on`": a key the answer tells the reader to put under a
    /// dependency, which compose refuses ("Additional property timeout is not allowed").
    static func proseKeyProblems(_ sentence: String) -> [DependsOnProblemFinding] {
        let text = unquoted(sentence)
        let plain = Sentences.plain(text)
        guard Words.containsAny(plain, ["depends_on"]), Words.containsAny(plain, adviceVerbs),
              Sentences.negationCount(Sentences.prose(text)) == 0,
              !Words.containsAny(plain, ["healthcheck", "health check"] + mistakeWords) else { return [] }
        return Sentences.codeSpans(text).compactMap { span in
            let key = String(span.prefix { $0 != ":" })
            guard span.contains(":"), timingKeys.contains(key) else { return nil }
            return DependsOnProblemFinding(problem: .unknownDependencyKey, subject: "", line: 0, detail: key)
        }
    }

    /// Failure phrases whose own "never" or "n't" is not a negation of the claim around them.
    static let failurePhrases = [("never becomes healthy", "stays unhealthy"),
                                 ("never gets healthy", "stays unhealthy"),
                                 ("never turns healthy", "stays unhealthy"), ("never passes", "keeps failing"),
                                 ("never completes", "keeps failing"), ("doesn't complete successfully", "fails"),
                                 ("does not complete successfully", "fails"), ("didn't complete successfully", "fails")]

    /// `docker compose up` written as code reads as the words "compose up", so "`docker compose up` fails" states
    /// that compose fails; a failure phrase loses its own negation.
    static func normalized(_ text: String) -> String {
        Sentences.pieces(text).map { piece in
            guard piece.isCode else {
                var prose = piece.text
                for (phrase, plain) in failurePhrases {
                    prose = prose.replacingOccurrences(of: phrase, with: plain, options: .caseInsensitive)
                }
                return prose
            }
            let words = piece.text.split(separator: " ").map(String.init)
            let start = words.firstIndex(of: "up").map { Array(words[..<$0]) }
            return ["docker compose", "docker-compose", "compose"].contains(start?.joined(separator: " ") ?? "")
                ? "compose up" : "`" + piece.text + "`"
        }.joined()
    }

    struct Statement: Hashable {
        let rule: DependsOnRule
        let affirmed: Bool
    }

    /// The rules a clause states. An instruction states nothing. A phrase that overlaps another cue's phrase which
    /// starts earlier gives way to it; two cues that still contradict each other state nothing.
    func rules(_ scan: Scan) -> [Statement] {
        guard !scan.clause.isInstruction else { return [] }
        var found: [(statement: Statement, range: Range<String.Index>)] = []
        for cue in RuleCues.all where !Words.containsAny(scan.plain, cue.excludes) && cue.topic(scan) {
            guard let (phrase, words) = scan.match(cue.phrases), !scan.hypothetical(before: phrase),
                  let negated = scan.turned(at: phrase, words: words, own: cue.ownNegation) else { continue }
            let (rule, affirmed) = cue.rule.canonical(affirmed: !negated)
            let range = phrase..<scan.plain.index(phrase, offsetBy: words.count)
            found.append((Statement(rule: rule, affirmed: affirmed), range))
        }
        let kept = found.filter { item in
            !found.contains { other in
                other.range.overlaps(item.range) && other.range.lowerBound < item.range.lowerBound
            }
        }.map(\.statement)
        var unique: [Statement] = []
        for statement in kept where !unique.contains(statement) { unique.append(statement) }
        return unique.filter { !unique.contains(Statement(rule: $0.rule, affirmed: !$0.affirmed)) }
    }

    /// The lines that state something, list markers dropped. Headings, blockquotes (someone else's words) and
    /// table rows state nothing, and neither do the items of a list whose lead line compares or denies.
    static func readable(_ lines: [String]) -> [String] {
        var kept: [String] = []
        var quietList = false
        for line in lines {
            let trimmed = line.trimmed
            if trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed.hasPrefix(">") || trimmed.hasPrefix("|") {
                continue
            }
            let item = withoutMarker(line)
            if item != line {
                if !quietList { kept.append(item) }
                continue
            }
            let plain = Sentences.plain(trimmed)
            quietList = trimmed.hasSuffix(":") && (Sentences.negationCount(plain) > 0
                || Words.containsAny(plain, RuleCues.comparisons))
            kept.append(line)
        }
        return kept
    }

    /// `- item`, `* item`, `1. item`: the item's text.
    static func withoutMarker(_ line: String) -> String {
        let trimmed = line.trimmed
        for marker in ["- ", "* ", "+ "] where trimmed.hasPrefix(marker) { return String(trimmed.dropFirst(2)) }
        if let dot = trimmed.firstIndex(of: "."), dot != trimmed.startIndex,
           trimmed[..<dot].allSatisfy(\.isNumber), trimmed[dot...].hasPrefix(". ") {
            return String(trimmed[trimmed.index(dot, offsetBy: 2)...])
        }
        return line
    }

    /// The sentence without quoted prose, code inside the quotes included: a claim in quotes is someone else's, and
    /// a quoted error message states nothing. A sentence whose quotes do not pair up is kept whole.
    static func unquoted(_ sentence: String) -> String {
        var text = ""
        var inQuote = false
        for piece in Sentences.pieces(sentence) {
            if piece.isCode {
                if !inQuote { text += "`" + piece.text + "`" }
                continue
            }
            let characters = Array(piece.text)
            for (index, character) in characters.enumerated() {
                if isQuote(characters, at: index) {
                    inQuote.toggle()
                } else if !inQuote {
                    text.append(character)
                }
            }
        }
        return inQuote ? sentence : text
    }

    /// The sentence without parenthesised asides, code inside them included.
    static func withoutAsides(_ sentence: String) -> String {
        var text = ""
        var depth = 0
        var inCode = false
        for character in sentence {
            if character == "`" { inCode.toggle() }
            if !inCode, character == "(" {
                depth += 1
                continue
            }
            if !inCode, character == ")", depth > 0 {
                depth -= 1
                continue
            }
            if depth == 0 { text.append(character) }
        }
        return depth == 0 ? text : sentence
    }

    /// A double or curly quote, or a straight single quote that opens after a space or closes before one; an
    /// apostrophe inside a word (`service's`) is neither.
    static func isQuote(_ characters: [Character], at index: Int) -> Bool {
        let character = characters[index]
        if "\"\u{201C}\u{201D}\u{2018}\u{2019}".contains(character) {
            return character != "\u{2019}" || !Words.isWord(index + 1 < characters.count ? characters[index + 1] : nil)
        }
        guard character == "'" else { return false }
        let before = index > 0 ? characters[index - 1] : nil
        let after = index + 1 < characters.count ? characters[index + 1] : nil
        return Words.isWord(before) != Words.isWord(after)
    }
}
