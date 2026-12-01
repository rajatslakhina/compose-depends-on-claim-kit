@testable import ComposeDependsOnClaimKit
import Testing

/// Sentences from neighbouring topics, read in a conversation about `depends_on`: none of them states anything the
/// kit judges.
@Suite("Other domains stay quiet")
struct CrossDomainProbes {
    static let sentences = [
        "In Terraform, `depends_on` only affects creation order; resources are destroyed in reverse order.",
        "A Kubernetes init container must finish before the app container starts.",
        "With systemd, `After=postgresql.service` orders the start but `Requires=` makes it fail if Postgres fails.",
        "In GitHub Actions, a job with `needs: build` still starts if `build` fails only when you add `if: always()`.",
        "Gradle's `dependsOn` runs the other task first, and the build fails if it fails.",
        "npm runs `prestart` before `start`, and if it exits non-zero, `start` does not run.",
        "In Airflow, a downstream task still starts when upstream fails if `trigger_rule` is `all_done`.",
        "Helm hooks with `pre-install` run before the release and the install fails if the hook fails.",
        "`restart: always` restarts the container whenever it crashes.",
        "The healthcheck runs every 5 seconds and marks the container unhealthy after 5 failures.",
        "`docker compose down -v` removes the named volumes in any order.",
        "Docker Swarm ignores `depends_on`, so services start in parallel.",
        "`pg_isready` returns 0 once Postgres accepts connections.",
        "`docker run --restart=on-failure` restarts the container when it exits non-zero.",
        "With `required: true` in the JSON schema, the field must be present."
    ]

    @Test func quiet() {
        for sentence in Self.sentences {
            #expect(checker.check(sentence, context: fileQuestion).findings.isEmpty, "\(sentence)")
        }
    }
}
