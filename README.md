# Forgeboard

**Repository intelligence with the evidence still attached.**

Forgeboard is a self-hostable Rails application that answers a concrete question:

> Is this GitHub repository healthy, maintainable, and reproducible — and what evidence supports that conclusion?

It connects to public GitHub repositories, captures a point-in-time evidence snapshot, applies a published deterministic scoring methodology, and keeps observed facts, calculated signals, and isolated verification results visibly separate. A missing signal produces a lower confidence score, not a guessed one.

- **Public demo account (development seed):** `ada@example.com` / `forgeboard-demo-123`
- No GitHub account is required to analyze public repositories.
- GitHub OAuth is optional and adds private-repository access and higher API limits.

![Workspace overview](docs/screenshots/dashboard.png)

## What it does

- **Connect repositories** by `owner/name` or GitHub URL. Remove and refresh them from the workspace.
- **Read an evidence-backed overview** of maintenance activity, CI reliability, releases, documentation, tests, dependency hygiene, and reproducibility.
- **Inspect every score** on a category page with the underlying signals, evidence, provenance, weight, and confidence.
- **Review a merged timeline** of commits, releases, pull requests, workflow runs, webhook deliveries, and verification runs.
- **Compare repositories** side by side, including measured coverage and unavailable categories.
- **Check reproducibility** with an inspection pass, and optionally run the repository's own build/test command in a hardened, network-restricted Docker container.
- **Review public supply-chain evidence** from lockfiles and OSV.dev, independent of GitHub's vulnerability-alert permission.
- **Track background work** through sync/analysis states, retries, webhook delivery records, verification history, and live Turbo Stream updates.
- **Receive signed GitHub webhooks** for push, release, pull request, and workflow-run events with delivery deduplication.

## Screens

| Workspace | Health evidence |
| --- | --- |
| ![Workspace dashboard](docs/screenshots/dashboard.png) | ![Health evidence](docs/screenshots/health.png) |

| Repository overview | Security review |
| --- | --- |
| ![Repository overview](docs/screenshots/repository.png) | ![Security review](docs/screenshots/security.png) |

| Repositories | Reproducibility history |
| --- | --- |
| ![Repository list](docs/screenshots/repositories.png) | ![Verification history](docs/screenshots/verification.png) |

| Methodology | Settings |
| --- | --- |
| ![Methodology](docs/screenshots/methodology.png) | ![Settings](docs/screenshots/settings.png) |

| Queue and cache health | |
| --- | --- |
| ![Background processing and sandbox policy](docs/screenshots/settings-operations.png) | |

A short walkthrough is available at [`docs/demo/forgeboard-demo.mp4`](docs/demo/forgeboard-demo.mp4).

[![Demo walkthrough](docs/screenshots/demo-overview.png)](docs/demo/forgeboard-demo.mp4)

## Stack

- Ruby 3.4.13 and Rails 8.1.4.1
- PostgreSQL 16 with Active Record
- Solid Queue for background jobs, Solid Cache for caching
- Action Cable with the PostgreSQL subscription adapter for Turbo Stream updates
- Hotwire (Turbo + Stimulus), import maps, Tailwind CSS, Chart.js
- Faraday for the GitHub REST API (API version `2022-11-28`) and OSV.dev
- RSpec, FactoryBot, Capybara, WebMock
- Docker and Docker Compose
- GitHub Actions CI

## Architecture

```
Browser
  │  Turbo / Stimulus / Tailwind / Chart.js
  ▼
Rails controllers ──────► PostgreSQL
  │                         ├─ workspaces, memberships, repositories
  │                         ├─ snapshots, metrics, health assessments
  │                         ├─ commits, releases, PRs, workflow runs
  │                         ├─ verification runs and steps
  │                         ├─ webhook deliveries
  │                         └─ Solid Queue / Solid Cache / Action Cable
  │
  ├─ SyncRepositoryJob ──► Repositories::Synchronizer
  │                         ├─ paginated GitHub REST collections
  │                         ├─ Documentation, Workflows, Testing, Dependencies
  │                         ├─ SecurityAudit::Review ──► OSV.dev + lockfiles + workflows
  │                         └─ rate-limit budget observations
  ├─ AnalyzeRepositoryJob ─► Health::Assessor ──► HealthAssessment
  ├─ ReproducibilityVerificationJob ─► Reproducibility::Processor
  │                                       ├─ Inspector (always)
  │                                       └─ attested Docker command (opt-in)
  ├─ ProcessGithubWebhookJob ─► normalized rows + refresh + live update
  └─ WorkspaceUpdates ────────► Turbo::StreamsChannel ──► browser
```

GitHub data is normalized into rows for fast views, while each sync also stores an immutable JSONB snapshot. Health scoring reads only the snapshot plus recorded verification history, so a later GitHub state cannot silently rewrite an earlier assessment.

Every displayed signal carries one of three provenance labels:

- **GitHub** — observed directly from the REST API or a verified webhook.
- **Forgeboard** — derived by deterministic rules from observed evidence.
- **Verification** — produced by an inspection or an isolated execution run.

## Background jobs and idempotency

- `SyncRepositoryJob` uses a per-repository Solid Queue concurrency limit, records failures, broadcasts live state, and retries rate limits and transient network/server errors with backoff. It checks the shared GitHub budget before starting.
- `AnalyzeRepositoryJob` upserts one assessment per snapshot, so repeat execution does not create duplicate scores.
- `ReproducibilityVerificationJob` is keyed by verification run and refuses already-terminal runs.
- `ProcessGithubWebhookJob` deduplicates delivery IDs at the database level and acknowledges unsupported event types without syncing.
- `SyncStaleRepositoriesJob` refreshes a bounded batch of stale repositories every ten minutes in production without touching repositories already queued or running.
- `Maintenance::RetentionJob` keeps the newest 20 snapshots per repository, removes snapshots older than 180 days, and prunes processed webhook payloads after 30 days.

Queues are separated so a slow repository analysis cannot starve webhook ingestion:

| Queue | Work |
| --- | --- |
| `analysis` | Health assessment computation |
| `sync`, `webhooks` | GitHub ingestion and signed delivery processing |
| `verification` | Reproducibility inspection and isolated execution |
| `default`, `mailers` | Application maintenance and mail |

`config/queue.yml` defines a worker pool for each group with independent process and thread counts. See [Operations and scale](#operations-and-scale).

## Scoring methodology

Health **v1.1.0** uses seven weighted categories. Every category exposes its inputs, availability, evidence, and status.

| Category | Weight | Representative signals |
| --- | ---: | --- |
| Maintenance activity | 20 | Recent commit cadence, latest commit age, issue and PR activity |
| CI reliability | 20 | Completed GitHub Actions run outcomes and recency |
| Release consistency | 10 | Latest release age, 12-month cadence, semantic tag format |
| Documentation | 15 | README substance, installation/usage/testing guidance, license, contributing, security, changelog |
| Testing and build evidence | 15 | Test files, framework, CI test command, README guidance, successful isolated execution |
| Dependency management | 10 | Manifests, lockfiles, Dependabot/Renovate configuration, public OSV matches, visible alert status |
| Reproducibility | 10 | Container definition, lockfile, test command, CI configuration, setup docs, isolated execution |

When a category cannot be measured, its weight is removed and the remaining weights are renormalized. The assessment records **coverage** (the sum of measured weights) and **confidence**:

| Coverage | Confidence |
| --- | --- |
| 85–100 | high |
| 65–84 | medium |
| 40–64 | low |
| below 40 | none; status becomes `insufficient_evidence` |

Scores map to grades A (90+), B (80–89), C (70–79), D (60–69), and F (<60). Status bands are Healthy (85+), Solid (70–84), Needs attention (55–69), and At risk (<55).

### Pagination and rate limits

GitHub REST collections are read through the `Link` header, not by assuming a single page. Forgeboard stores the number of items and pages read plus `complete`/`truncated` flags for commits, releases, pull requests, workflow runs, and workflows. The repository overview renders that **evidence window**, so a bounded read is visibly bounded.

A sync uses at most two pages (200 items) for commits, releases, pull requests, and workflow runs, and one page for workflow definitions. The client itself enforces a hard ceiling of six pages and 500 items per collection. If GitHub reports more data than the window contains, the snapshot says so and the UI marks the window `bounded` rather than treating it as complete history.

Rate-limit headers are cached in Solid Cache and shared by web and worker processes. When the remaining core budget is at or below `FORGEBOARD_GITHUB_MIN_REMAINING` (default 5), new syncs are deferred until the reset time with a visible status instead of burning retries against an exhausted quota. A `403`/`429` response is mapped separately from a permission denial, and retry timing uses GitHub's reset header when present.

### Supply-chain review

The repository security page is built from public evidence and does not depend on a privileged GitHub token:

- Parses concrete versions from up to eight supported lockfiles: `Gemfile.lock`, `package-lock.json`, `yarn.lock`, `pnpm-lock.yaml`, `requirements.txt`, `Pipfile.lock`, `poetry.lock`, `uv.lock`, `Cargo.lock`, `go.sum`, `composer.lock`, `mix.lock`, and `gradle.lockfile`.
- Queries up to 150 packages against public [OSV.dev](https://osv.dev) in batches, enriches up to 25 advisories, and caches results for six hours.
- Resolves platform-specific lockfile entries (for example `nokogiri 1.19.5-aarch64-linux-gnu`) by retrying the versionless gem name, and reports one finding per advisory and package rather than one per installed version.
- Separates advisory matching from repository policy: security policy, Dependabot/Renovate configuration, workflow permissions, `pull_request_target`, and tag-pinned actions.
- Reports unsupported or unparsable files as skipped rather than guessing.
- Shows GitHub alert visibility as `visible`, `disabled`, or `not visible to token`. The alert check is marked *context only*: it carries no score weight, and a token that cannot read alert settings removes context rather than a category of finding.

The security review score is a separate 0–100 policy score. It is not the health score and it is not an audit. A repository can have a high health score and a failing advisory check, and the UI shows both facts.

### Reproducibility, honestly

Inspection always checks for a container definition, lockfile, test command, CI configuration, setup documentation, and recorded test evidence. Inspection alone is capped at **60** and labeled as inspection-only.

Isolated execution is disabled unless all of the following are true:

1. `FORGEBOARD_REPRO_EXECUTION=enabled`
2. The repository is public.
3. The repository is listed in `FORGEBOARD_REPRO_ALLOWED_REPOS` (or `*`).
4. The Docker CLI and daemon are available to the worker.

The container runs with:

- `--network none` by default, `--cap-drop ALL`, `no-new-privileges`, and `--init`.
- A read-only root filesystem, an unprivileged user (`1000:1000` by default), and writable tmpfs mounts only for `/tmp`, `/run`, and `/var/tmp`.
- PID, memory, CPU, and file-descriptor limits, plus a bounded timeout.
- A workspace bind mount as the only repository path.
- Optional gVisor (`runsc`) or Kata runtime selection. `FORGEBOARD_REPRO_REQUIRE_STRONG_ISOLATION=true` refuses to run on runc instead of silently downgrading.

Commands are allowlisted, shell-control characters are rejected, and credential patterns are refused. Each run stores a sandbox attestation (runtime, root filesystem mode, user, capabilities, network, limits) alongside the command and output. A successful execution adds +10 to the reproducibility category; a failed execution caps the category at 55. If execution is unavailable, that fact is recorded as an unavailable step and is never presented as a pass.

> The development environment used to build this project runs the app inside WSL2 without a Docker daemon. Forgeboard therefore reports isolated execution as unavailable there rather than pretending it ran. Run Docker Compose on a host with a Docker daemon to exercise this path.

## Live updates

Successful syncs, analysis completions, webhook-triggered refreshes, and verification events broadcast to a workspace Turbo Stream. The workspace overview, repository overview, and timeline subscribe to the same `[workspace, :updates]` stream and prepend typed event rows with provenance labels. Action Cable uses the PostgreSQL adapter, so the web process and workers share events through the application database without an extra Redis service.

Live updates are a convenience layer. The database snapshot remains the source of truth: reloading the page shows the same stored evidence, and a missed broadcast cannot change a score.

## Operations and scale

Solid Queue, Solid Cache, and Action Cable use PostgreSQL. That keeps the deployment small and makes jobs and cache inspectable with SQL, but it is not a streaming platform. The application ships with practical controls rather than an unbounded queue:

- Dedicated worker pools for `analysis`, `sync/webhooks`, `verification`, and `default/mailers`.
- Tunable threads and processes per pool: `JOB_ANALYSIS_THREADS`, `JOB_INGEST_THREADS`, `JOB_VERIFICATION_THREADS`, `JOB_DEFAULT_THREADS`, and matching `*_PROCESSES` variables.
- Dispatcher batch size and polling interval controlled by `SOLID_QUEUE_BATCH_SIZE` and `SOLID_QUEUE_POLLING_INTERVAL`.
- Separate connection pool sizes for the queue and cache databases (`QUEUE_DB_POOL`, `CACHE_DB_POOL`).
- A size cap for Solid Cache (`SOLID_CACHE_MAX_SIZE`, default 512 MB).
- Daily retention for snapshots and webhook payloads, plus the standard Solid Queue finished-job cleanup.
- The settings page reports pending jobs, failed executions, recurring tasks, queue pools, and cache cap using the live queue tables.

Scale workers horizontally with `docker compose up --scale worker=2` after raising the database connection budget. Sustained job volumes should still be capacity-tested; database-backed queues trade operational simplicity for throughput that is lower than a dedicated broker at very large scale.

## Getting started

### Requirements

- Ruby 3.4.13
- PostgreSQL 16 (or Docker)
- Node is **not** required; JavaScript is served through import maps.

### Local setup

```bash
bundle install
cp .env.example .env
# Edit .env: set POSTGRES_* and SECRET_KEY_BASE.
bin/rails db:prepare
bin/rails db:seed
bin/dev
```

`bin/dev` starts the Rails server, Tailwind watcher, and Solid Queue worker. Open <http://localhost:3000>. Sign in with the demo account or create your own.

To seed three real repositories as well:

```bash
FORGEBOARD_SEED_REPOSITORIES=true bin/rails db:seed
```

### Docker Compose

```bash
cp .env.example .env
# Set SECRET_KEY_BASE and POSTGRES_PASSWORD.
docker compose build
docker compose up
```

The compose stack runs PostgreSQL, the Rails web process, and a Solid Queue worker. The app is available at <http://localhost:3000>. The entrypoint prepares the database before boot. The worker receives the queue, cache, retention, and sandbox settings from the same `.env` file.

### Environment

| Variable | Purpose |
| --- | --- |
| `SECRET_KEY_BASE` | Required in production |
| `DATABASE_URL` or `POSTGRES_*` | Database connection |
| `GITHUB_TOKEN` | Optional fallback token for public data and unauthenticated users |
| `GITHUB_CLIENT_ID` / `GITHUB_CLIENT_SECRET` | Enable GitHub OAuth |
| `GITHUB_WEBHOOK_SECRET` | Global webhook signing secret |
| `FORGEBOARD_APP_URL` | Public base URL used for mailer links and OAuth callback construction |
| `FORGEBOARD_ALLOWED_HOSTS` | Host allowlist |
| `FORGEBOARD_REPRO_EXECUTION` | `enabled` to permit isolated execution |
| `FORGEBOARD_REPRO_ALLOWED_REPOS` | Comma-separated allowlist |
| `FORGEBOARD_REPRO_IMAGE` | Defaults to `ruby:3.4-slim` |
| `FORGEBOARD_REPRO_NETWORK` | `bridge` only if a build genuinely needs network; defaults to `none` |
| `FORGEBOARD_REPRO_TIMEOUT` | Per-command timeout in seconds (default 300) |
| `FORGEBOARD_REPRO_READ_ONLY` | Read-only root filesystem; default `true` |
| `FORGEBOARD_REPRO_USER` | Container user; default `1000:1000` |
| `FORGEBOARD_REPRO_RUNTIME` | Optional `runsc` or `kata-runtime` |
| `FORGEBOARD_REPRO_REQUIRE_STRONG_ISOLATION` | Refuse to execute without a strong runtime |
| `FORGEBOARD_GITHUB_MIN_REMAINING` | Reserve before deferring syncs (default 5) |
| `FORGEBOARD_REFRESH_INTERVAL_MINUTES` | Stale-repository threshold (default 30) |
| `FORGEBOARD_REFRESH_BATCH_SIZE` | Maximum repositories per refresh pass (default 25) |
| `FORGEBOARD_SNAPSHOT_KEEP` | Newest snapshots retained per repository (default 20) |
| `FORGEBOARD_SNAPSHOT_RETENTION_DAYS` | Snapshot age limit (default 180) |
| `FORGEBOARD_WEBHOOK_RETENTION_DAYS` | Processed webhook retention (default 30) |
| `QUEUE_DB_POOL` / `CACHE_DB_POOL` | Connection pools for the queue and cache databases |
| `SOLID_CACHE_MAX_SIZE` | Solid Cache size cap in MB (default 512) |
| `JOB_*_THREADS` / `JOB_*_PROCESSES` | Per-pool worker sizing |
| `CABLE_DATABASE_URL` | Optional explicit Action Cable database URL |

The full reference is in [`.env.example`](.env.example).

## GitHub integration

### Token fallback

Without OAuth, Forgeboard reads public repository metadata anonymously. Unauthenticated GitHub API limits are low; set `GITHUB_TOKEN` for a shared public-data token. A user's OAuth token is encrypted with Active Record encryption and is never rendered.

### OAuth

Create a GitHub OAuth App with the callback `https://YOUR_HOST/auth/github/callback`, set the client ID and secret, and restart the app. Connecting GitHub stores the encrypted token and profile; disconnecting clears the token without deleting the account.

### Webhooks

The settings page exposes the workspace webhook endpoint and a per-repository signing secret. Configure a GitHub webhook for:

- Content type: `application/json`
- Secret: the generated secret (or `GITHUB_WEBHOOK_SECRET`)
- Events: pushes, releases, pull requests, workflow runs

Forgeboard verifies the raw body with HMAC-SHA256 in constant time, rejects payloads over 1 MB, deduplicates by `X-GitHub-Delivery`, and records ignored or failed deliveries for inspection. Unknown repositories cannot be verified with a per-repository secret; use the global secret if you need to acknowledge them. Accepted deliveries are processed asynchronously and broadcast to the workspace stream; ordering is not guaranteed.

## Security notes

- Passwords use `has_secure_password` with a 10-character minimum.
- Sessions are signed, HttpOnly, SameSite=Lax cookies; sign-out destroys the server-side session.
- GitHub tokens and webhook secrets are encrypted at rest.
- CSRF protection is enabled; only the signed webhook endpoint is exempt.
- Webhook signatures are compared with `ActiveSupport::SecurityUtils.secure_compare`.
- Verification commands reject shell metacharacters, credential patterns, and unknown executables.
- Isolated runs use a read-only root filesystem, an unprivileged user, dropped capabilities, `no-new-privileges`, resource limits, and no network by default.
- Repository access is authorized through workspace membership on every request.
- Rate limits protect sign-in, sign-up, repository connection, and verification requests.
- External advisory links are generated from OSV identifiers rather than accepting arbitrary URLs from the advisory payload.
- Brakeman, `bundler-audit`, import-map audit, and dependency review run in CI.

## Testing

```bash
RAILS_ENV=test bin/rails db:prepare
bundle exec rspec
bundle exec rubocop
bundle exec brakeman --no-pager
bin/importmap audit
```

The suite covers authentication and authorization, model invariants, GitHub API error mapping and Link-header pagination, core-versus-search rate-budget accounting, rate-limit deferral, webhook signatures and deduplication, synchronization/idempotency, lockfile parsing, OSV platform-version resolution and advisory deduplication, review policy scoring, scoring determinism and weight renormalization, inspection and sandbox attestation, queue/retention jobs, live broadcasts, request flows, and a Capybara workspace journey. Network access is blocked by WebMock except for localhost.

## Scope and residual constraints

These are the remaining boundaries of the design, not hidden behavior:

- **GitHub evidence is a bounded snapshot.** Collections are paginated and labeled, but historical backfill is not performed: the snapshot reflects what the API returned at sync time. If GitHub is rate-limited, the sync is deferred or the affected category is marked unavailable; it is never silently replaced with stale data. A repository with more activity than the bounded window is explicitly marked `bounded`.
- **Public advisory matching is not a security audit.** OSV covers known advisories for parsed ecosystems, but it cannot see unpublished issues, secrets, insecure runtime configuration, or code-level flaws. GitHub vulnerability alerts appear only when the token is authorized to read them; the public scan runs independently. Neither result is a professional security assessment.
- **Isolated execution is hardened but shares a kernel under runc.** The sandbox uses a read-only root filesystem, an unprivileged user, dropped capabilities, resource limits, and a network namespace. Those controls reduce risk, but they are not equivalent to a dedicated hostile-code execution service. Operators who need stronger isolation must install gVisor or Kata and enable `FORGEBOARD_REPRO_REQUIRE_STRONG_ISOLATION`. Command allowlisting is intentional; arbitrary build systems are not accepted.
- **Database-backed queues have a throughput ceiling.** Dedicated pools, batch sizing, polling intervals, cache caps, and retention make high volume predictable, but Solid Queue is not a dedicated event broker. Sustained job volumes must be capacity-tested, and multiple web/worker processes consume database connections.
- **Webhook processing is asynchronous, not ordered.** A delivery is verified, deduplicated, and enqueued; processing may arrive after a newer sync. The periodic sync remains the source of truth, and live updates can be missed without changing stored evidence.
- **Only GitHub is supported.** GitLab, Bitbucket, and self-hosted GitHub Enterprise are out of scope.

## Roadmap

- Signed snapshot export and comparison over time
- Per-category scoring trends with historical charts
- Configurable scoring profiles per workspace
- GitHub App installation tokens and fine-grained permissions
- Runtime-enforced seccomp profiles and rootless execution defaults
- SARIF and CI artifact ingestion as additional evidence
- Team roles beyond owner/admin/member

## Contributing

Issues and pull requests are welcome. Run the test and static-analysis commands above before opening a PR. Do not commit secrets or production data.

## License

MIT. See [LICENSE](LICENSE).
