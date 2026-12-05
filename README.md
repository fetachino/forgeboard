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
- **Check reproducibility** with an inspection pass, and optionally run the repository's own build/test command in an isolated, network-restricted Docker container.
- **Track background work** through sync/analysis states, retries, webhook delivery records, and verification history.
- **Receive signed GitHub webhooks** for push, release, pull request, and workflow-run events with delivery deduplication.

## Screens

| Workspace | Health evidence |
| --- | --- |
| ![Workspace dashboard](docs/screenshots/dashboard.png) | ![Health evidence](docs/screenshots/health.png) |

| Repositories | Reproducibility history |
| --- | --- |
| ![Repository list](docs/screenshots/repositories.png) | ![Verification history](docs/screenshots/verification.png) |

| Methodology | Settings |
| --- | --- |
| ![Methodology](docs/screenshots/methodology.png) | ![Settings](docs/screenshots/settings.png) |

A short walkthrough is available at [`docs/demo/forgeboard-demo.mp4`](docs/demo/forgeboard-demo.mp4).

[![Demo walkthrough](docs/screenshots/demo-overview.png)](docs/demo/forgeboard-demo.mp4)

## Stack

- Ruby 3.4.13 and Rails 8.1.4
- PostgreSQL 16 with Active Record
- Solid Queue for background jobs, Solid Cache for caching
- Hotwire (Turbo + Stimulus), import maps, Tailwind CSS, Chart.js
- Faraday for the GitHub REST API (API version `2022-11-28`)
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
  │                         └─ webhook deliveries
  │
  ├─ SyncRepositoryJob ──► Repositories::Synchronizer ──► GitHub REST API
  │                              └─ Documentation, Workflows,
  │                                 Testing, Dependencies analyzers
  ├─ AnalyzeRepositoryJob ─► Health::Assessor ──► HealthAssessment
  ├─ ReproducibilityVerificationJob ─► Reproducibility::Processor
  │                                       ├─ Inspector (always)
  │                                       └─ hardened Docker command (opt-in)
  └─ ProcessGithubWebhookJob ─► normalized repository rows + refresh
```

GitHub data is normalized into rows for fast views, while each sync also stores an immutable JSONB snapshot. Health scoring reads only the snapshot plus recorded verification history, so a later GitHub state cannot silently rewrite an earlier assessment.

### Background jobs and idempotency

- `SyncRepositoryJob` uses a per-repository Solid Queue concurrency limit, records failures, and retries rate limits and transient network/server errors with backoff.
- `AnalyzeRepositoryJob` upserts one assessment per snapshot, so repeat execution does not create duplicate scores.
- `ReproducibilityVerificationJob` is keyed by verification run and refuses already-terminal runs.
- `ProcessGithubWebhookJob` deduplicates delivery IDs at the database level and acknowledges unsupported event types without syncing.

## Scoring methodology

Health **v1.0.0** uses seven weighted categories. Every category exposes its inputs, availability, evidence, and status.

| Category | Weight | Representative signals |
| --- | ---: | --- |
| Maintenance activity | 20 | Recent commit cadence, latest commit age, issue and PR activity |
| CI reliability | 20 | Completed GitHub Actions run outcomes and recency |
| Release consistency | 10 | Latest release age, 12-month cadence, semantic tag format |
| Documentation | 15 | README substance, installation/usage/testing guidance, license, contributing, security, changelog |
| Testing and build evidence | 15 | Test files, framework, CI test command, README guidance, successful isolated execution |
| Dependency management | 10 | Manifests, lockfiles, Dependabot/Renovate configuration, visible alert status |
| Reproducibility | 10 | Container definition, lockfile, test command, CI configuration, setup docs, isolated execution |

When a category cannot be measured, its weight is removed and the remaining weights are renormalized. The assessment records **coverage** (the sum of measured weights) and **confidence**:

| Coverage | Confidence |
| --- | --- |
| 85–100 | high |
| 65–84 | medium |
| 40–64 | low |
| below 40 | none; status becomes `insufficient_evidence` |

Scores map to grades A (90+), B (80–89), C (70–79), D (60–69), and F (<60). Status bands are Healthy (85+), Solid (70–84), Needs attention (55–69), and At risk (<55).

### Reproducibility, honestly

Inspection always checks for a container definition, lockfile, test command, CI configuration, setup documentation, and recorded test evidence. Inspection alone is capped at **60** and labeled as inspection-only.

Isolated execution is disabled unless all of the following are true:

1. `FORGEBOARD_REPRO_EXECUTION=enabled`
2. The repository is public.
3. The repository is listed in `FORGEBOARD_REPRO_ALLOWED_REPOS` (or `*`).
4. The Docker CLI and daemon are available to the worker.

The container runs with `--network none` by default, `--cap-drop ALL`, `no-new-privileges`, PID/memory/CPU limits, a workspace bind mount, and bounded timeouts. Commands are allowlisted, shell-control characters are rejected, and credential patterns are refused. A successful execution adds +10 to the reproducibility category; a failed execution caps the category at 55. If execution is unavailable, that fact is recorded as an unavailable step and is never presented as a pass.

> The development environment used to build this project runs the app inside WSL2 without a Docker daemon. Forgeboard therefore reports isolated execution as unavailable there rather than pretending it ran. Run Docker Compose on a host with a Docker daemon to exercise this path.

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

The compose stack runs PostgreSQL, the Rails web process, and a Solid Queue worker. The app is available at <http://localhost:3000>. The entrypoint prepares the database before boot.

### Environment

| Variable | Purpose |
| --- | --- |
| `SECRET_KEY_BASE` | Required in production |
| `DATABASE_URL` or `POSTGRES_*` | Database connection |
| `GITHUB_TOKEN` | Optional fallback token for public data and unauthenticated users |
| `GITHUB_CLIENT_ID` / `GITHUB_CLIENT_SECRET` | Enable GitHub OAuth |
| `GITHUB_WEBHOOK_SECRET` | Global webhook signing secret |
| `FORGEBOARD_APP_HOST` | Public host used for OAuth callback and webhook URL display |
| `FORGEBOARD_ALLOWED_HOSTS` | Host allowlist |
| `FORGEBOARD_REPRO_EXECUTION` | `enabled` to permit isolated execution |
| `FORGEBOARD_REPRO_ALLOWED_REPOS` | Comma-separated allowlist |
| `FORGEBOARD_REPRO_IMAGE` | Defaults to `ruby:3.4-slim` |
| `FORGEBOARD_REPRO_NETWORK` | `bridge` only if a build genuinely needs network; defaults to `none` |
| `FORGEBOARD_REPRO_TIMEOUT` | Per-command timeout in seconds (default 300) |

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

Forgeboard verifies the raw body with HMAC-SHA256 in constant time, rejects payloads over 1 MB, deduplicates by `X-GitHub-Delivery`, and records ignored or failed deliveries for inspection. Unknown repositories cannot be verified with a per-repository secret; use the global secret if you need to acknowledge them.

## Security notes

- Passwords use `has_secure_password` with a 10-character minimum.
- Sessions are signed, HttpOnly, SameSite=Lax cookies; sign-out destroys the server-side session.
- GitHub tokens and webhook secrets are encrypted at rest.
- CSRF protection is enabled; only the signed webhook endpoint is exempt.
- Webhook signatures are compared with `ActiveSupport::SecurityUtils.secure_compare`.
- Verification commands reject shell metacharacters, credential patterns, and unknown executables.
- Repository access is authorized through workspace membership on every request.
- Rate limits protect sign-in, sign-up, repository connection, and verification requests.
- Brakeman, `bundler-audit`, import-map audit, and dependency review run in CI.

## Testing

```bash
RAILS_ENV=test bin/rails db:prepare
bundle exec rspec
bundle exec rubocop
bundle exec brakeman --no-pager
bin/importmap audit
```

The suite covers authentication and authorization, model invariants, GitHub API error mapping, webhook signatures and deduplication, synchronization/idempotency, scoring determinism and weight renormalization, inspection and sandbox policy, jobs, request flows, and a Capybara workspace journey. Network access is blocked by WebMock except for localhost.

## Limitations

- GitHub REST snapshots are point-in-time and limited by pagination and API rate limits. The UI reports when a category is unavailable.
- Repository health is not a security audit. Vulnerability alerts are only reported when the token can see them.
- Isolated execution is intentionally restricted and supports a command allowlist, not arbitrary build systems. It is not a sandbox for hostile code at the level of a dedicated execution service.
- Solid Queue and Solid Cache use the database; very high job volumes need dedicated tuning.
- Only GitHub is supported. GitLab, Bitbucket, and self-hosted GitHub Enterprise are out of scope.
- Webhook processing is near-real-time, not a streaming event system; the periodic sync remains the source of truth.

## Roadmap

- Signed snapshot export and comparison over time
- Per-category scoring trends with historical charts
- Configurable scoring profiles per workspace
- GitHub App installation tokens and fine-grained permissions
- Optional isolated execution runner with rootless containers and seccomp profiles
- SARIF and CI artifact ingestion as additional evidence
- Team roles beyond owner/admin/member

## Contributing

Issues and pull requests are welcome. Run the test and static-analysis commands above before opening a PR. Do not commit secrets or production data.

## License

MIT. See [LICENSE](LICENSE).
