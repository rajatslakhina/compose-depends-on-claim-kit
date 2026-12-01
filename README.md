# ComposeDependsOnClaimKit

Ask a model what `depends_on` does and the mistakes are specific. "With `restart: true`, Compose restarts `web` when
`db` crashes": it does not, `restart: true` only follows explicit Compose operations such as `docker compose restart
db`. "If `db` turns unhealthy later, Compose stops `web`": a condition is checked once, before `web` starts. "Compose
remembers that `migrate` finished and skips it next time": every `docker compose up` runs it again. Ask for a file and
you may get `- db:` with a `condition:` under it in a list, or `db: {restart: true}` without a condition, or a
`timeout:` under the dependency. Compose refuses all three.

ComposeDependsOnClaimKit reads what an answer says about compose `depends_on` and checks it against what Docker
Compose 2.32.4 does: the conditions (`service_started`, `service_healthy`, `service_completed_successfully`),
`required: false`, `restart: true`, start and stop order, and the shape of the `depends_on` section itself. Where the
conversation shows a compose file, it also checks what the answer says one service of that file waits for. It is part
of an ecosystem of Swift packages around
[ProviderGatewayKit](https://github.com/rajatslakhina/foundation-model-provider-gateway): the gateway gets the answer,
this kit says which parts of it are wrong and what is true instead.

![Architecture](Screenshots/architecture.svg)

## What it checks

**Statements** (10 pairs; never where the Docker docs and Compose 2.32.4 disagree; one, the one-shot rerun, rests on
the oracle alone because the docs say nothing about it):

| Wrong as stated | What compose does |
|---|---|
| A condition keeps watching: an unhealthy dependency later stops or restarts the dependent | Checked once, before the dependent starts |
| With `service_healthy` / `service_completed_successfully`, a failed dependency still lets the dependent start | `up` stops ("dependency failed to start", "didn't complete successfully: exit 3"); the dependent is never started |
| `restart: true` restarts the dependent when the dependency crashes or its restart policy restarts it | Only `docker compose restart` (an explicit Compose operation) |
| `required: false` lets a service depend on one the file does not define | Still refused ("depends on undefined service") |
| With `required: false`, a failed or disabled dependency still stops `up` | Compose warns ("optional dependency \"db\" failed to start") and starts the dependent |
| `stop` / `down` ignore `depends_on`, or stop in start order | Dependents first, in reverse dependency order |
| A one-shot `service_completed_successfully` job runs only on the first `up` | It runs again on every `up` |
| The short form (`depends_on: [db]`) waits for the healthcheck | It is `service_started`; only `service_healthy` waits for health |
| In the long form `condition` is optional | Refused: "condition is required" |
| Conditions were removed in file format 3 / need `version: "2.1"` | A caveat, not wrong: Compose v2 ignores `version:` and accepts them; docker-compose 1.x with a 3.x file did not |

**What a service of the file waits for**: "`worker` waits until `db` is healthy" is checked against `worker`'s entry
(`service_started` in the file: wrong). "`docker compose restart db` restarts `web` too" is checked against
`restart: true` on `web`'s entry.

**File problems** in the answer's own compose file (a problem the question's file already has is quoted, not
flagged): an invalid `condition`, a long-form entry without `condition`, a list item that is not a name, a key other
than `condition`/`required`/`restart` (or `x-`), `depends_on` as a string, an entry that is not a mapping, a duplicate,
a non-boolean `required`, a numeric `restart`, and cycles through `depends_on`, `links`, `volumes_from` and
`network_mode: service:`. A timing key the answer tells the reader to put under a dependency ("add `timeout: 60s`
under `db` in `web`'s `depends_on`") is flagged too.

Left to other kits on purpose: "`depends_on` waits until the database is ready" and `service_healthy` on a service
without a healthcheck ([ComposeClaimKit](https://github.com/rajatslakhina/compose-claim-kit)), what a command starts
and `--no-deps` ([ComposeProfileClaimKit](https://github.com/rajatslakhina/compose-profile-claim-kit)). One mistake,
one note.

## Install

```swift
.package(url: "https://github.com/rajatslakhina/compose-depends-on-claim-kit.git", from: "1.0.0")
```

```swift
.product(name: "ComposeDependsOnClaimKit", package: "compose-depends-on-claim-kit")
```

No dependencies. Swift 6, macOS 13, iOS 16, tvOS 16, watchOS 9.

## Usage

```swift
import ComposeDependsOnClaimKit

let checker = DependsOnClaimChecker()
let report = checker.check(answer, context: question)   // the question carries the compose file
switch report.verdict {
case .noClaims, .verified: break
case .caution, .wrong:
    for correction in report.corrections { print(correction) }
}

// The problems compose refuses a file for, without an answer around it.
let problems = checker.problems(in: yaml)   // [.conditionMissing at line 5, ...]

// One conversation, turn by turn.
let ledger = DependsOnLedger()
let first = await ledger.review(answer1, context: question)
let second = await ledger.review(answer2)   // the file from turn 1 still counts; repeats are marked
```

With ProviderGatewayKit, run it on the text the gateway returns, before the user reads it, and show the corrections
as a note under the answer.

## What the oracle showed

Docker Compose 2.32.4, Engine 27.4 (colima), `alpine:3.20` with `pull_policy: never`; every case in its own project
(`Scripts/oracle/`).

- **54 `docker compose config` cases.** `condition` must be one of the three values (`service_ready`, `healthy`,
  `SERVICE_HEALTHY` and a list are refused). The long form needs `condition` ("condition is required", also in the
  compose spec schema). `- db:` with settings is "depends_on.0 must be a string". `timeout:`, `interval:`, `wait:`
  are "Additional property ... is not allowed"; `x-` keys pass. `required: yes` and `required: "false"` are refused,
  `restart: "yes"` is accepted, `restart: 3` is not. Cycles are refused through `required: false` entries and `links`
  too. `required: false` on an undefined service is still refused. `version: "3.8"` with `service_healthy` is accepted.
- **20 runtime cases.** A non-zero `service_completed_successfully` exit or a never-healthy `service_healthy`
  dependency fails `up` and leaves the dependent `created`, never started; with `required: false` both only warn and the
  dependent starts. A dependency that turns unhealthy later does not restart the dependent, even with `restart: true`.
  `docker compose restart db` restarts `web` only with `restart: true`; a dependency the runtime restarted six times
  left `web` alone. `stop` and `down` stopped `web`, then `api`, then `db`; `docker compose stop db` stopped only `db`.
  A finished one-shot job ran again on the next `up`.
- **Where the kit stays silent.** Recreating `db` (a config change and `up`) restarted `web` with *and* without
  `restart: true`; the docs describe `restart: true` as what does it. `docker compose stop db` leaving `web` running is
  not in the docs. The kit judges neither.

## How it reads an answer

Each sentence is split into clauses; headings, blockquotes, table rows, quoted text, questions and instructions state
nothing. A rule needs its topic and a phrase in the same clause, and no negation other than one just before the phrase
(a phrase such as "isn't defined" carries its own). A sentence that names a dependent and its required
`service_healthy` / `service_completed_successfully` dependency of the file lets a later clause lean on it ("If `db`
never becomes healthy, Compose prints a warning and starts `web` anyway"). After a change the conversation does not show
("Then ... `api` starts anyway", once the answer has suggested `required: false`), the file is not used.

## Demo

`swift run ComposeDependsOnClaimDemo` checks four answers to one question with a migration job, a healthchecked
database and `restart: true` (38 lines, identical on every run and on Linux):

![Demo](Screenshots/demo-output.svg)

## Quality

![Quality gates](Screenshots/quality-gates.svg)

- `swift build`: 0 errors, 0 warnings. `swift test --enable-code-coverage --no-parallel`: **45 tests in 11 suites**.
- `llvm-cov`: **100.00% of lines (1470) and functions (354)** on all 21 library files; regions 99.22%. Measure with `--no-parallel` (`Scripts/coverage.sh`): parallel Swift Testing can drop
  profile counts.
- `swiftlint lint --strict` (SwiftLint 0.63.2): 0 violations.
- **Parity:** 50 of 50 `docker compose config` verdicts match the reader (33 refused with the expected problem, 17
  accepted with none; `Scripts/parity.py` writes the fixture). Undefined dependencies and a quoted `"false"` are left
  out: the first is ComposeClaimKit's, the second this reader cannot tell from a plain `false`.
- **Probes:** 15 sentences from neighbouring tools (Terraform, Kubernetes, systemd, GitHub Actions, Gradle, npm,
  Airflow, Helm, restart policies, Swarm) get no note.
- **Blind sets** (agents that read no code and no probes): set 1, **0 of 40 correct answers flagged**, 2 of 10 wrong
  caught at first, 9 of 10 after structural recall fixes, 0 of 12 other-domain answers read. Set 2, measured before
  any change it could prompt: **0 of 30 flagged**, 2 of 10 caught; 8 of 10 after the fixes, 0 of 30 still (one
  correct answer was flagged during the fixes, a sentence about the file after the answer's own edit, and fixed
  structurally). Set 3, written after the fixes and measured once with no change after it: **0 of 40 flagged**, 5 of 10 caught; ComposeClaimKit, ComposeProfileClaimKit and HealthcheckClaimKit flag none of the 17 wrong answers this kit catches in sets 1 and 2. All three sets are test suites.
- **Linux** (`swift:6.0` image): builds, all tests pass, demo output byte-identical to macOS.

Recall misses kept on purpose: claims about Swarm (sentences that mention it are not read), "`service_started` waits
until the API answers" (readiness wording), and "`api` won't start without the profile" (what a command starts).

## Still open

- Pair claims about stop order ("`db` goes first and `web` last") and start order without a state word.
- `restart: true` on recreate, and `docker compose stop db` scope: Compose 2.32.4 and the docs differ or the docs are
  silent.
- Statements whose negation sits away from the verb ("`restart: true` reacts to `docker compose restart`, not to
  crashes") are left unread.
- Compose jobs and `pre_start` steps (newer Compose than this oracle).

## License

MIT. See [LICENSE](LICENSE).
