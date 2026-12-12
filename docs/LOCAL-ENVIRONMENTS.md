# Local Development Environments

This document describes setup and different local development environments available for the Card Almanac application.

## Initial Setup

To setup the Card Almanac to work with the Trading Card API, create a `.env` file with the following variables set.
Real credentials belong only in this untracked `.env`. Never put them in `.env.local`: that file is tracked and
published, and CI's secret scan fails on a credential there (#463).

```dotenv
# Trading Card API Configuration
# Preferred: a read-only portal API key. A tc_test_ key suits local runs.
TRADINGCARDAPI_API_KEY=<your portal API key>

# OAuth client credentials. The app falls back to these when
# TRADINGCARDAPI_API_KEY is blank (#524), and the full stack's admin service
# always needs them, because it writes to the API and portal keys are read-only.
TRADINGCARDAPI_CLIENT_ID=<client ID>
TRADINGCARDAPI_CLIENT_SECRET=<client secret>

# Brevo (formerly SendinBlue) Integration (for the newsletter signup).
# Deliberately not MIX_-prefixed: Laravel Mix inlines every MIX_* variable
# into the public JS bundle, which would publish the key (#426).
BREVO_API_KEY=<your brevo api key>
```

## Application Keys

`APP_KEY` is **not committed to this repository** (#430). Nothing needs to be set
up for it locally: the local and test entrypoints source
`.docker/scripts/ensure-app-key.sh`, which exports a freshly generated ephemeral
key whenever `APP_KEY` is unset or empty.

The practical consequence is that the key changes on every container start, so
existing session cookies stop decrypting and you are logged out after a
`make up`. To keep a stable session across restarts, pin one in your own
untracked `.env`:

```bash
# Generate once, then paste into .env (which is gitignored).
echo "APP_KEY=base64:$(head -c 32 /dev/urandom | base64)"
```

`docker-compose.yml` passes `APP_KEY` through to the app container, overriding the
blank value from `.env.local`; recreate the container (`make up`) after pinning it.

The `tcapi` and `admin` services in the full stack no longer receive an `APP_KEY`
from this repository at all. Each runs another project's image, and each of those
images ships its own local key in its own baked `.env`; setting the variable here
-- even to an empty string -- would shadow it, because Laravel's immutable
`Dotenv` will not overwrite an environment variable that is already present, and
the container would boot into "No application encryption key has been specified".
If one of those containers ever does need a specific key, set it in that
project's repository rather than here.

In production the key is supplied by the `APP_KEY` repository secret, written
into `cardalmanac.env` by `.github/workflows/deployment.yaml` and read by
Compose when `deploy.sh` brings the stack up. `.docker/prod.docker-compose.yaml`
declares it as a mandatory substitution, so a deploy with the secret missing
fails loudly rather than silently falling back to some other key.

## Local Mail

The full stack's `admin` container defaults to the `log` mail driver, so mail is
written to the container log instead of being delivered and **no credential is
required** for local development. No Mailgun credential is committed to this
repository.

To exercise real Mailgun delivery locally, set all three variables in your own
untracked root `.env`:

```dotenv
MAIL_DRIVER=mailgun
MAILGUN_DOMAIN=<your mailgun sending domain>
MAILGUN_SECRET=<your mailgun api key>
```

Compose substitutes them into the `admin` service; leaving them unset keeps the
`log` default.

## Local TLS certificates

The self-signed dev TLS certificates for `cardalmanac.dev`, `api.tradingcardapi.dev`,
and `admin.tradingcardapi.dev` are **generated locally, not committed to the repo**
(#425). Committing them meant every developer shared the same private key, and
the certs expired silently in the tree (the api/admin certs sat expired since
2022; `cardalmanac.dev` expires 2026-10-08).

```bash
make certs
```

`make up`, `upd`, `up-full`, and `upd-full` all depend on `certs`, so a plain
`make upd` generates them automatically on first run — this is a one-command
setup, not an extra step. The generator (`.docker/scripts/generate-dev-certs.sh`)
is idempotent: an existing cert/key pair is left alone. Pass `--force` to
regenerate (e.g. after the `cardalmanac.dev` cert expires):

```bash
.docker/scripts/generate-dev-certs.sh --force
```

**Directory-mount guard.** `docker-compose.yml` and
`.docker/docker-compose.full.yml` bind-mount each cert as an individual file
using the long bind syntax with `create_host_path: false`. If you run
`docker compose up` directly (bypassing `make`) before certs exist, this makes
the container fail fast with a clear "path does not exist" error, instead of
Docker silently creating a directory at the cert's path and nginx failing
confusingly inside the container.

**Local gitleaks caveat.** CI's secret scan (`secret-scan.yaml`) runs
`gitleaks dir` against a **fresh checkout**, which has no generated certs on
disk and stays green. If you run `gitleaks dir` locally _after_ `make certs`,
it will flag the generated `.key` files in your own working tree — this is
expected, not a regression, since the keys are real (if locally-scoped)
private key material sitting on disk. Scan a fresh clone or `git worktree`
instead of your working dev tree if you need a clean local read.

## Upgrading an existing MySQL 8.0 volume

The local `mysql` service runs MySQL 8.4 to match production. MySQL 8.4 removed the
`--default-authentication-plugin` option and no longer loads `mysql_native_password`
by default, so a data directory created under the old `mysql:8.0` image fails after
an in-place upgrade with:

```text
ERROR 1524 (HY000): Plugin 'mysql_native_password' is not loaded
```

Pick one of the two fixes.

**Recreate the volume (recommended).** Local data is disposable and the init scripts
rebuild the schema:

```bash
docker compose down
rm -rf ./.docker/storage/db/   # or the path in DOCKER_VOLUME_MYSQL_STORAGE
make upd
```

**Keep your data.** MySQL 8.4 cannot log in to an account that still uses the
disabled plugin, and that includes `root`, so the container has to be started once
with the plugin re-enabled. Add `--mysql-native-password=ON` as a temporary `command`
on the `mysql` service in `docker-compose.yml`:

```yaml
mysql:
    image: mysql:8.4
    command: ["--mysql-native-password=ON"]
```

Start the container with the existing volume, connect as root, and convert each
affected account to `caching_sha2_password`, using the host that account actually has.
Check with `SELECT user, host, plugin FROM mysql.user;`. Compose does not set
`MYSQL_ROOT_HOST`, so `root` is `'root'@'localhost'`, not `'root'@'%'`:

```sql
ALTER USER 'root'@'localhost' IDENTIFIED WITH caching_sha2_password BY '<root-password>';
ALTER USER '<user>'@'%' IDENTIFIED WITH caching_sha2_password BY '<password>';
```

Then remove the temporary `command` line and run `docker compose up -d` again so the
server returns to the 8.4 defaults.

Fresh volumes need neither step.

## Environment Overview

The Card Almanac project supports multiple local development configurations to match different development needs:

- **⚡ Minimal Almanac**: Lightweight almanac development (almanac + database only)
- **🔧 Full Development**: Complete local stack with all services

## Environment Configurations

### 1. Minimal Almanac (Almanac Only)

**Use Case**: Lightweight almanac development without additional services

```bash
docker compose up -d
```

Or

```bash
make upd
```

**What runs locally:**

- ✅ Card Almanac app (8541) <https://cardalmanac.dev:8541/>
- ✅ MySQL database (13307)

**External dependencies:**

- 🌐 Trading Card API (`host.docker.internal:8243`)

**Best for:**

- Almanac UI/UX development
- Database schema changes
- Fast iteration on almanac features
- Minimal resource usage
- Quick development cycles
- Testing almanac changes independently

---

### 2. Full Development Stack

**Use Case**: Complete local development with all services

```bash
make upd-full  # Uses .docker/docker-compose.full.yml
```

**What runs locally:**

- ✅ Card Almanac app (8541) <https://cardalmanac.dev:8541/>
- ✅ Trading Card API (8243) <https://api.tradingcardapi.dev:8243/>
- ✅ Admin interface (8480) <https://admin.tradingcardapi.dev:8480/>
- ✅ MySQL database (13307)

**External dependencies:** None

**Best for:**

- Full-stack feature development
- Almanac + API integration work
- Testing complete workflows
- Debugging cross-service issues
- Admin interface development
- Testing API hotfixes and custom branches
- End-to-end testing

## Configuration Files

| File                              | Purpose                         | Environment      |
| --------------------------------- | ------------------------------- | ---------------- |
| `docker-compose.yml`              | Base almanac services (minimal) | Minimal Almanac  |
| `.docker/docker-compose.full.yml` | Adds API + Admin                | Full Development |
| `.env.local`                      | Tracked repository defaults     | Development      |
| `.gitleaks.toml`                  | Secret-scanning rules (CI gate) | All              |

### Browser tests and the removed Dusk stack

This repository ships **no Laravel Dusk stack**. `laravel/dusk` is not a
dependency, `tests/Browser/` does not exist, and the `.docker/dusk.*` compose
files it once carried were an unwired copy of another repository's stack — four
of their bind mounts pointed at paths that do not exist here. They were removed
in #461. Browser coverage for the Trading Card API lives in
`cardtechie/tradingcardapi-admin`.

The OAuth client ID / secret pair (since replaced by `TRADINGCARDAPI_API_KEY`) formerly
committed in that compose file was a fixture for the API's `ClientTokenSeeder`,
which refuses to run unless `APP_ENV=testing` — no automated path could insert
it into a production database. The literals themselves were replaced with
environment substitutions in #430. Card Almanac now prefers
`TRADINGCARDAPI_API_KEY` and falls back to the OAuth client ID and secret while
the key is blank, all read from the developer's untracked `.env`, as **Initial
Setup** above describes. The `make up` / `upd` / `up-full` / `upd-full` targets
fall back to `.env.local` when no `.env` is present, but that file is tracked
and holds repository defaults only, so with no `.env` the app runs with no API
credential. Never add the key or the client pair to `.env.local`. (The full
stack's `admin` service always reads the OAuth client ID and secret, because it
writes to the API and portal keys are read-only.)

## Port Reference

| Environment          | Almanac | API      | Admin | MySQL |
| -------------------- | ------- | -------- | ----- | ----- |
| **Minimal Almanac**  | 8541    | External | -     | 13307 |
| **Full Development** | 8541    | 8243     | 8480  | 13307 |

## Common Workflows

### 🚀 Quick Almanac Development

```bash
# Start minimal stack (almanac + database only)
docker compose up -d

# Access almanac at https://localhost:8541
# Uses external API automatically
```

### 🔧 Full-Stack Development

```bash
# Start complete local stack
make upd-full

# Almanac: https://localhost:8541
# API: https://localhost:8243
# Admin: https://localhost:8480
```

### 🧪 Testing API Changes

```bash
# Test API changes with full local stack
make upd-full

# Test specific API branch/tag
DOCKER_TAG_TCAPI=my-hotfix-branch make upd-full

# Test at https://localhost:8541
```

### 🐛 Debugging API Integration

```bash
# Start with local API for debugging
make upd-full

# Make API changes and restart API container
docker compose -f docker-compose.yml -f .docker/docker-compose.full.yml restart tcapi

# Test integration at https://localhost:8541
```

### 🎨 Almanac UI Development

```bash
# Start minimal environment for UI work
make upd

# Make UI changes, they hot-reload automatically
# Test against external API (no local API needed)
```

## Environment Variables

### Minimal Almanac (.env.local)

`.env.local` is **tracked on purpose**. It holds repository defaults so that
`make up`, the image build, and GitHub Actions work from a clean clone with no
per-developer setup. Do not re-file it as something to untrack or replace with
an `.env.example` template -- that was proposed and ruled out on #463.

The rule for editing it: **repository defaults only, never a key or a secret.**
The file is published with the repository, and it is also baked into the image
as `.env` (`Dockerfile:195`), so anything added to it ships in both. Real values
belong in your untracked root `.env`. The rule is stated in a header comment at
the top of the file, and CI enforces it: the `env-local-credential-assignment`
rule in `.gitleaks.toml` fails the Secret Scan workflow on any non-empty value
assigned to a credential-shaped key (`*_KEY`, `*_SECRET`, `*_TOKEN`,
`*_PASSWORD`, `*_CLIENT_ID`, `*_DSN`, ...) in this file. The only values CI
accepts on such a key are deliberate non-secrets, each matched as the whole
value:

- the local-only MySQL literal `password` (bare, or in double or single quotes),
  or a `${VAR:-password}` default, on `DB_PASSWORD`, `MYSQL_PASSWORD`, or
  `MYSQL_ROOT_PASSWORD`. `docker-compose.yml` defaults to the same literal.
- the documentation placeholders `base64:REDACTED` and `base64:your-key-here`,
  on any key.

Only `DB_PASSWORD=password` is actually used. The others are admitted because the
same global allowlist in `.gitleaks.toml` also covers the compose files and feeds
the history-purge generator. None of them is a credential, and any
longer or different value on these keys is still flagged.

A selection of its values:

```bash
APP_KEY=                            # Blank on purpose: generated per container
TRADINGCARDAPI_URL=https://tcapi    # Local API hostname (docker-compose.yml overrides it for the minimal stack)
DB_HOST=mysql
DB_DATABASE=cardadmin
DB_PASSWORD=password                # Local-only literal, allowlisted in .gitleaks.toml
```

`APP_KEY` is the value most at risk: a key committed here would become every
container's fallback key. It is deliberately left blank -- see
[Application Keys](#application-keys).

### Full Development (values seen by the containers)

`.docker/docker-compose.full.yml` supplies these, but not all from the same
place. The first three are hardcoded in the compose file; the `MAIL_*` entries
are `${VAR:-default}` substitutions read from your untracked root `.env`, and
the values shown are what you get when it leaves them unset.

```bash
TRADINGCARDAPI_URL=https://tcapi:443  # Set in the compose file
DB_HOST=mysql                         # Set in the compose file
DB_DATABASE=tradingcards              # Set in the compose file
MAIL_DRIVER=log                       # From root .env; default: mail goes to the container log
MAILGUN_DOMAIN=                       # From root .env; blank unless opting into Mailgun
MAILGUN_SECRET=                       # From root .env; blank unless opting into Mailgun
```

To change a `MAIL_*` value, edit your root `.env` -- not the compose file. See
[Local Mail](#local-mail) for the Mailgun opt-in.

### `.env.example` reference

The full set of variables `.env.example` groups and documents, alongside their
requirement level:

| Variable(s)                                                                                                     | Required?    | Notes                                                                                                                                       |
| --------------------------------------------------------------------------------------------------------------- | ------------ | ------------------------------------------------------------------------------------------------------------------------------------------- |
| `APP_NAME`, `APP_ENV`, `APP_KEY`, `APP_DEBUG`, `APP_URL`                                                        | Required     | See [Application Keys](#application-keys) for `APP_KEY`                                                                                     |
| `LOG_CHANNEL`, `LOG_DEPRECATIONS_CHANNEL`, `LOG_LEVEL`                                                          | Required     |                                                                                                                                             |
| `DB_*`                                                                                                          | Required     |                                                                                                                                             |
| `BROADCAST_DRIVER`, `CACHE_DRIVER`, `FILESYSTEM_DISK`, `QUEUE_CONNECTION`, `SESSION_DRIVER`, `SESSION_LIFETIME` | Required     | Driver selection, not credentials                                                                                                           |
| `TRADINGCARDAPI_URL`                                                                                            | **Required** |                                                                                                                                             |
| `TRADINGCARDAPI_API_KEY`                                                                                        | **One of**   | Preferred read-only portal key; no card data without it or the client pair below                                                            |
| `TRADINGCARDAPI_CLIENT_ID`, `TRADINGCARDAPI_CLIENT_SECRET`                                                      | **One of**   | OAuth, used by the app only while `TRADINGCARDAPI_API_KEY` is blank; **always required** by the full stack's admin, which writes to the API |
| `TRADINGCARDAPI_SSL_VERIFY`                                                                                     | Required     | `true` unless pointed at a local self-signed API instance                                                                                   |
| `MIX_APP_URL`                                                                                                   | **Required** | Inlined at build time; a missing value silently breaks nav links (renders `undefined/app`, etc.)                                            |
| `MAIL_*`, `MAILGUN_DOMAIN`, `MAILGUN_SECRET`                                                                    | Optional     | See [Local Mail](#local-mail)                                                                                                               |
| `BREVO_API_KEY`                                                                                                 | Optional     | Newsletter double opt-in; never MIX\_-prefix (#426)                                                                                         |
| `PRODUCT_CTA_API_ENABLED`, `PRODUCT_CTA_API_URL`                                                                | Optional     |                                                                                                                                             |

Three variables `config/blog.php` reads are **deliberately left out** of
`.env.example`: `BLOG_SOURCE_PATH`, `BLOG_ARTICLE_BASE_TEMPLATE`, and
`BLOG_LIST_BASE_TEMPLATE`. All three have working defaults, so listing them
would only re-pad the file. Set them in your own untracked `.env` if you need
to override the blog source path or templates.

The stock Laravel `AWS_*`, `PUSHER_*` / `MIX_PUSHER_*`, `MEMCACHED_*`, and
`REDIS_*` blocks are intentionally **not** in `.env.example` — the app does not
use those drivers (Pusher is commented out in `resources/js/bootstrap.js`), and
their `config/*.php` defaults keep working without them being set at all.

## Pointing the App at a Live or Staging API

Some checks have to run against a real API rather than a local stack — notably
the browse-count capture in
[DRAFT-STATUS-GATE-VERIFICATION.md](DRAFT-STATUS-GATE-VERIFICATION.md), whose
whole point is that a real request carrying the real token is the only thing
that can observe a silent server-side gate.

Set these in your untracked `.env` and restart the container:

```dotenv
TRADINGCARDAPI_URL=https://api.tradingcardapi.com
TRADINGCARDAPI_API_KEY=<the portal API key for that environment>
```

`docker compose exec caapp php artisan tradingcardapi:auth-mode` prints which
credential is in use (`api_key`, or the `oauth2` fallback) without printing it.

Then run the capture inside the app container:

```bash
docker compose exec caapp php artisan browse:capture-counts \
  --set=<a set id with a checklist> \
  --out=storage/app/browse-counts-before.json
```

Notes:

- **Credentials are per environment.** An API key issued by a local API's
  portal will authenticate against that local API and fail against a remote
  one; the capture records the
  failure rather than aborting, so check the artifact's `failures` map before
  trusting a run.
- **`TRADINGCARDAPI_SSL_VERIFY` should stay `true`** against a real API. It
  exists for local instances without a valid certificate, and turning it off
  against a remote host hides a genuine trust failure.
- **The artifact records `TRADINGCARDAPI_URL` in its header**, so a capture
  taken against the wrong environment is detectable after the fact — and
  `browse:capture-counts --compare` warns when two artifacts disagree on it.

## Choosing the Right Environment

| Scenario                 | Recommended Environment | Command                                        |
| ------------------------ | ----------------------- | ---------------------------------------------- |
| Almanac UI changes       | Minimal Almanac         | `make upd`                                     |
| API integration work     | Full Development        | `make upd-full`                                |
| Admin interface work     | Full Development        | `make upd-full`                                |
| Testing API changes      | Full Development        | `make upd-full`                                |
| Hotfix validation        | Full Development        | `DOCKER_TAG_TCAPI=hotfix-branch make upd-full` |
| Database migrations      | Minimal or Full         | `make upd` or `make upd-full`                  |
| Performance testing      | Full Development        | `make upd-full`                                |
| Set browsing development | Minimal Almanac         | `make upd`                                     |
| Checklist functionality  | Minimal or Full         | `make upd` or `make upd-full`                  |

## Benefits

- ✅ **Flexible development** - Choose the right environment for your task
- ✅ **Resource efficient** - Run only what you need for almanac development
- ✅ **Simple setup** - Just two environments to understand
- ✅ **Easy testing** - Switch environments as needed
- ✅ **Backward compatible** - Existing workflows unchanged
- ✅ **Independent development** - Work on almanac without running full stack
- ✅ **Cross-project consistency** - Matches admin and API project patterns

## Troubleshooting

### External API Connection Issues

If the minimal environment can't connect to the external API:

1. Ensure the external API is running at `host.docker.internal:8243`
2. Check your `.env` file has a valid `TRADINGCARDAPI_API_KEY`, or the OAuth client pair while the key is blank
3. Verify firewall settings allow Docker to access host network

### Full Stack Issues

If the full environment has problems:

1. Check all services are running: `docker compose -f docker-compose.yml -f .docker/docker-compose.full.yml ps`
2. View logs: `docker compose -f docker-compose.yml -f .docker/docker-compose.full.yml logs`
3. Restart specific service: `docker compose -f docker-compose.yml -f .docker/docker-compose.full.yml restart caapp`

### Database Issues

For database problems in either environment:

1. Reset database: `make clean-docker` (warning: destroys all data)
2. Check MySQL logs: `docker compose logs mysql`
3. Connect to database: `docker compose exec mysql mysql -u root -p`
