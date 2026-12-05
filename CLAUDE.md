# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Gopamin is a CLI tool for scaffolding Go projects based on Clean Architecture principles and the Standard Go Project Layout. It generates boilerplate Go projects with various configurations for web apps, APIs, broker-driven workers, and hello-world applications.

## Build and Run Commands

```bash
# Build the CLI
go build -o gopamin github.com/bezmoradi/gopamin

# Install the latest release (scripts/install.sh, rendered per release), or build it with Go
curl -fsSL https://github.com/bezmoradi/gopamin/releases/latest/download/install.sh | sh
go install github.com/bezmoradi/gopamin@latest

# Build a release locally (needs a clean tree; VERSION must equal constants.go's without the v)
scripts/release.sh 1.4.0 /tmp/gopamin-dist

# Run commands
gopamin version
gopamin new -h
gopamin new -n my-app -t api -f echo -l log -d mysql
# an API that also produces/consumes events and owns a database:
gopamin new -n my-app -t api -f echo -b kafka -d postgres -l slog
# a broker-driven worker that persists what it consumes:
gopamin new -n my-worker -t worker -b kafka -d postgres -l slog
```

## Architecture

### Package Structure

- `main.go` - Entry point, invokes root command
- `internal/commands/` - Cobra CLI commands and validation
- `internal/project/` - The `Project` type every template renders with, plus the derived predicates (`PublishesEvents`, `HasCompose`, `IsRelational`, `HasHTTP`, ...) that both the scaffolder and the templates branch on
- `internal/scaffolder/` - Project scaffolding logic (data-driven recipes + one build function per project type)
- `internal/templates/` - Embedded template files (using Go's `embed`)
- `scripts/` - Release tooling: `release.sh` (archives + checksums), `release-install.sh` (renders `install.sh`), `install.sh` (the one-command installer template); see Version Management

### Key Design Patterns

**Data-driven generation**: The scaffolder keeps the *variation* between project types / platforms / databases / loggers as plain recipe data and shares the build logic. The flow is:
1. CLI parses flags → `Project` struct created
2. `generate` creates a `generator` (sticky first error, collected modules) and `buildersMap[ProjectType]` dispatches to `buildAPI` / `buildWebApp` / `buildWorker` / `buildHelloWorld` (`builder.go`)
3. That build function reads its recipe (e.g. `apiRecipes[Platform]`), emits its own files and its `.env`/README parts; `buildDatabase(g, db)` emits the repository stack; `buildCommon(g)` then emits everything the types share (logger, broker, otel/auth/openapi, `.env`, README, Makefile, compose, configs, tools, lint configs, and a Dockerfile for every type but hello-world)
4. `fileGenerator` renders each template, runs `go/format.Source` on `.go` output (so generated code is always `gofmt`-clean), then writes the file; every failure, including an unknown template key, is returned as an error
5. External commands run (git init; `go mod init` pinned to `generatedGoVersion`; `go get module@version` from `modulePins` in `versions.go`, never `-u`, plus the `securityFloor` transitive pins; `go mod tidy`). On failure the partial project directory is rolled back.

(There is no `director`/builder-interface ceremony — those were removed in favor of the recipe tables.)

**Template Registry**: `internal/templates/main.go` embeds every template in one `embed.FS` and maps each key to `{src, out}` (`registry`); `Lookup(key)` returns the content and output path, or an error for an unknown key. The `api/`, `common/`, `database/`, `hello-world/`, `microservice/` and `web-app/` directories are template data, not Go packages. Templates that render to the same path (`.env`, `README.md`, `Makefile`) are concatenated in the order the builder lists them.

### Supported Configurations

- **Project Types** (`-t`): hello-world, web-app, api, worker
- **HTTP Frameworks** (`-f`): echo, chi, gin, http, gorilla, httprouter, graphql (api only; web-app has the first six) — required for api/web-app
- **Message Brokers** (`-b`): kafka, rabbitmq, redis — required for worker, optional for api/web-app
- **Databases** (`-d`): mysql, mariadb, postgres, sqlite, mongodb, cassandra, dynamodb, badgerdb — optional for all types
- **Loggers** (`-l`): log, slog, logrus, zap — required
- **CI** (`-c`): github, gitlab — optional (omit for none); emits a build/test/`make lint`/`make arch-check` pipeline (`.github/workflows/ci.yml` or `.gitlab-ci.yml`)
- **Auth** (`-a`): jwt — optional, api only; bearer-token middleware on every app route plus a demo `POST /login` (`internal/adapters/handlers/auth`, `cmd/hashpassword`, a `JWT_*`/`AUTH_*` block in `.env`)
- **Observability** (`-o`): otel — optional for api/web-app/worker; OpenTelemetry traces and runtime metrics over OTLP (`internal/adapters/observability`, an `OTEL_*` block, a collector service in compose)
- **OpenAPI** (`-s`): swagger — optional, REST api only; a templated `openapi.yaml` plus Swagger UI at `/swagger`

A `worker` is a broker-driven service with no HTTP server. An `api`/`web-app` given a `-b` broker emits a producer (publishes `user.created`/`user.updated`/`user.deleted` domain events on writes, via an `EventPublisher` port + the service's `WithPublisher`) **and** a consumer loop running alongside the HTTP server (one binary, shared core, graceful shutdown; a consumer failure stops the server and exits 1). `redis` is **not** a database — it's a cache/broker, offered only via `-b`.

Events: the core owns `domain.Event`; `internal/adapters/events` (arch component `events`) owns the wire format, a versioned JSON envelope with a UUID id, and `events.NewPublisher(broker)` implements the port. Broker adapters only move bytes (`Produce`, `Consume(ctx, func(ctx, []byte) error)`), commit/ack after the handler succeeds and retry a failing handler with backoff (Kafka: consumer group `KAFKA_GROUP_ID`; RabbitMQ: durable queue, confirms, manual ack; Redis: at-most-once pub/sub). Topic/queue/channel and group default to `Project.Slug()`. A worker with a database persists `user.created` via `CreateOnce(eventID, name)` (worker-only port method `InsertOnce`; SQL/Mongo use a unique `event_id` column/index, Cassandra/DynamoDB/Badger key by the event id), so redeliveries don't duplicate rows.

**Combination matrix** — the validators (`internal/commands/validators.go`, which read the allowed values from the recipe tables via `scaffolder.ProjectTypes()`/`Frameworks()`/`Brokers()`/`Databases()`/`Loggers()`/`CIs()`) accept **2,016** distinct flag combinations of `gopamin new -t <type> -f <framework> -b <broker> -d <database> -l <logger> -n <name>`. Rules: `-l` is required for every type; `-f` is required for api/web-app and rejected for hello-world/worker; `-b` is required for worker and optional for api/web-app; `-d` is optional for all. Selection is orthogonal — any framework pairs with any broker (or none), any database (or none), and any logger.

| Type (`-t`) | Framework (`-f`) | Broker (`-b`) | Database (`-d`) | × Loggers | = Combos |
|------|------|------|------|------|------|
| hello-world | none | none | none + any of 8 = 9 | 4 | 36 |
| api | echo, chi, gin, http, gorilla, httprouter, graphql (7) | none + any of 3 = 4 | none + any of 8 = 9 | 4 | 1,008 |
| web-app | the same minus graphql (6) | none + any of 3 = 4 | none + any of 8 = 9 | 4 | 864 |
| worker | none | any of 3 (required) = 3 | none + any of 8 = 9 | 4 | 108 |
| **Total** | | | | | **2,016** |

The 8 databases (`-d`): mysql, mariadb, postgres, sqlite, mongodb, cassandra, dynamodb, badgerdb. The 3 brokers (`-b`): kafka, rabbitmq, redis. The 4 loggers (`-l`): log, slog, logrus, zap. The 2,016 counts what the validators *accept* — a representative cross-section is build-tested. That's 504 structural (type × framework × broker × database) layouts × 4 loggers. Recompute when adding a framework/broker/database/logger.

The optional `-c` (CI: none/github/gitlab) is an **orthogonal, combination-invariant** dimension: it multiplies the accepted total by 3 (→ **6,048**) but the generated pipeline is identical regardless of type/framework/broker/database/logger, so only one CI-on project per platform needs build-testing. The table above is left at 2,016 (the structural matrix) since `-c` adds nothing structural. `-a`, `-o` and `-s` are left out of the count too; test them on a few shapes each.

### Recipe & dispatch tables (in `internal/scaffolder/`)

- `buildersMap` - project type → build function (`buildAPI`, `buildWebApp`, `buildWorker`, `buildHelloWorld`)
- `apiRecipes` / `webRecipes` - framework → template-file keys + Go modules to `go get`
- `databaseRecipes` - database → repository file, modules (consumed by `buildDatabase`)
- `loggerRecipes` - logger → logger file + modules (consumed by `buildLogger`)
- `workerRecipes` - broker → modules (also used to fetch the broker module when api/web-app add `-b`)
- `Project.HasCompose()` (in `internal/project`) - whether to emit the merged `docker-compose.yml` + `docker-*` make targets (a containerized database, a broker, or `-o otel`; sqlite/badgerdb are embedded). AGENTS.md uses the same method, so the docs can't drift from the files

To add a framework/database/broker/logger, add one recipe entry (plus its templates) rather than a new builder struct. Docker artifacts are assembled from one conditional `common/files/docker-compose.tmpl` (services chosen by `.Database`/`.Broker`), so any database+broker combination merges into a single compose file. Every compose service has a healthcheck that passes only once clients can connect, and `make docker-up` runs `docker compose up -d --wait`: generated apps fail fast at startup (a 5 s ping, one broker dial), so "healthy" must mean "ready". The RabbitMQ check is a TCP connect, never the Erlang CLI (run as root before the broker writes its cookie, the CLI writes one the broker can't read, and the broker exits). (The CLI flag is `-f/--framework`; internally the framework value is still carried on `Project.Platform`, and the broker templates still live under `microservice/` with keys `*-microservice-*` — both pending an internal cosmetic rename.) One `http-main` and one `http-server` template serve every api/web-app (REST, GraphQL, web; with or without a database), one `worker-main` every worker, and the mysql templates serve mariadb too. Framework adapters return a plain `http.Handler` (`NewRouter` for REST/web, `NewHandler` for GraphQL); `server.Serve` mounts it behind the shared middleware chain, so no HTTP type lives in `internal/core`.

### Generated Project Structure (Clean Architecture)

Generated projects follow this layout:
- `cmd/` - Entry points (`main.go` with a `run() error`, so deferred `Close` calls run; plus `cmd/server/` for api/web, whose `Serve(ctx, handler, logger, checks...)` returns errors; plus `cmd/hashpassword` with `-a jwt`)
- `internal/core/user/{domain,ports,services}` - the user aggregate: entities and events (`domain.User{ID,Name}`, `domain.Event`), ports (`Update`/`Delete` return `domain.ErrUserNotFound`; constructors return errors), and `services.UserService`
- `internal/adapters/` - repositories (each `New()`/`Ping`/`Close`; `memory` when there is no `-d`), handlers (incl. `health` with readiness checks and `middleware`), loggers, brokers (bytes only), `events` (the envelope), `observability`, `api`
- `internal/web/` - web-app only: HTML templates (incl. `error.html`) and CSS embedded via `//go:embed` (binary is self-contained)
- `migrations/` - relational only; SQLite also embeds it (`migrations/migrations.go`) and applies it at startup
- `configs/`, `tools/`, and an `AGENTS.md` (agent/contributor guidance) at the project root

### Architecture Boundary Enforcement

**Every** generated project ships a `.go-arch-lint.yml` (template: `common/files/arch-lint.tmpl`) plus `make arch` / `make arch-check` targets — including a plain hello-world, whose config is a thin variant (no `domain`/`services`; just `cmd`/`configs`/`tools`/`loggers`/`ports`). This makes the Clean Architecture dependency rule (which AGENTS.md/README describe in prose) a *build-enforced* invariant via [go-arch-lint](https://github.com/fe3dback/go-arch-lint), pinned and invoked as `go run …@<version>` (never added to the generated `go.mod`; version lives in `makefile.tmpl` as `GO_ARCH_LINT_VERSION`).

Load-bearing decisions (all empirically verified against go-arch-lint **v1.15.0**, schema version 3 — do not change without re-verifying):
- **The component set is templated per project, not a static superset.** A component whose glob matches zero directories makes go-arch-lint exit 1, so `arch-lint.tmpl` declares only the components a given project actually has (guards on `.ProjectType`/`.Platform`/`.Broker`/`.Database`; e.g. a plain hello-world omits `domain`/`services` entirely, and `ports` becomes a leaf there). Adapter *categories* still use combination-invariant globs (`handlers/*`, `repositories/*`, `loggers/*`, `brokers/*`), so the specific framework/db/logger/broker needs no per-combo work — only whole-component presence varies.
- **`excludeFiles: ["^.*_test\\.go$"]`** — tests may wire real adapters to the code under test; boundaries are enforced on the production import graph. (The generated service test no longer needs it: it uses a `fakeRepository` defined in the test, and api/web-app without `-d` use `repositories/memory` at runtime — the old `mock` package had both roles.)
- **`deepScan: false`** — deepScan traces DI data-flow and misattributes `cmd`'s wiring as a phantom adapter→service edge.
- **`depOnAnyVendor: false`; vendors granted per-adapter via `anyVendorDeps`.** The core (domain/ports/services) is genuinely pure (zero third-party imports), so it gets **no** vendor grant — a driver/framework leaking into the core is a hard failure. `arch-check` greps the linter banner and refuses to pass if the base or vendor-import linter has been silently turned off (exits 0 while `Off`).

To add a new generated adapter *category* (a new top-level dir), add a matching component to `arch-lint.tmpl` — otherwise deny-by-default (`workdir: .`) makes `make arch` fail on the unattached package.

## Dependencies

The CLI itself depends on:
- `github.com/spf13/cobra` - CLI framework
- `github.com/fatih/color` - Terminal colors
- `gopkg.in/yaml.v3` - test-only (validates the generated `.go-arch-lint.yml` in `templates_test.go`)

`github.com/joho/godotenv` is **not** a CLI dependency — it is `go get`-installed into *generated* projects (for `.env` loading), passed as a string in `scaffolder.go`. (`promptui`/`readline` were dropped in the `ec0c90c` refactor and removed from `go.mod` by `go mod tidy` here.)

## Testing

The CLI has one test file on purpose: verify changes by generating real projects, not by adding CLI unit tests. Tests inside generated projects (the templates' `*_test.tmpl`) can change freely.

`go test ./...` runs `internal/templates/templates_test.go` — a hermetic smoke test that (a) renders every template with **one** representative api shape and `go/parser`-parses the Go output (branches for other shapes — worker-only blocks, other databases/brokers — are checked only by generating projects) and (b) renders `.go-arch-lint.yml` across every project shape, YAML-parsing each and asserting no dependency rule references an undeclared component (no project generation, no network). This catches template-directive/Go-syntax errors and arch-config regressions fast. After changing templates or the scaffolder, also generate a few real projects and run `go build` / `go vet` / `golangci-lint` / `go test` **and `make arch`** on them (the YAML parse alone can't catch an empty-glob component or an unattached package — only real `go-arch-lint check` on the generated tree can).

For a change that reaches runtime (compose, adapters, `cmd/`), pick shapes that between them use every affected flag value and run them: `make docker-up`, `make migrate-up` for postgres/mysql/mariadb, then the app or its image (AGENTS.md "Container image" lists the host overrides), and drive it: `/healthz`, `/readyz`, a create/read/update/delete round trip, events consumed, a clean stop. Generate into a throwaway directory, give Docker resources unique names, and remove them afterwards (`make docker-down-rm-vol`).

## Proctor

`proctor/` specifies the CLI surface and the generated tree with [Proctor](https://github.com/bezmoradi/proctor)'s 0.8 series, through its `cli` driver. Proctor's `docs/` is the reference; `requires` in `proctor/proctor.yaml` names the release series (`proctor: "0.8"`) and every feature used.

Run it from the repository root, with `proctor` on `PATH` and the network on (prepare fetches modules):

```sh
sh proctor/env/run.sh        # proctor validate, then proctor run --instances 1
sh proctor/env/run.sh 3 --only bas-004 --report /tmp/gopamin-report.json
```

`proctor run` runs the environment itself (`environment:` in `proctor.yaml`):

- `env/prepare.sh` (once per run) builds gopamin from the checkout with the Go that `go.mod` names into `$TMPDIR/gopamin-proctor/<checksum of the checkout path>/bin`, then generates every shape in `env/shapes.txt` with `GOPROXY=off` and `GOSUMDB=off` against the module cache `$TMPDIR/gopamin-proctor/modcache`, which every checkout on the machine shares. Shapes that fail offline are generated again with the network on (and the default checksum database, so new modules are checked as they enter the cache), then offline again; any that still fail stop the run, with logs under `.../warm/`. It skips the shapes when nothing in `internal/`, `go.mod`, `go.sum` or `proctor/env/` changed since they last passed: about 2 s, against about 45 s on an empty cache.
- `env/up.sh` gives each instance `$PROCTOR_INSTANCE_DIR/{bin/gopamin, work/, go.env, binding.yaml}` and writes `GOPAMIN_PROCTOR_HOME=<that folder>` to `PROCTOR_ENV_FILE`; the binding passes it to the cli driver as `GOPAMIN_PROCTOR_HOME_env`. `env/down.sh` removes them. Proctor's logs are in `$TMPDIR/proctor-instances/gopamin/` (`prepare.log`, `<n>/up.log`).

### Writing scenarios

- **Generate:** `cli.run` with `command: new` and the flags as `args`, named `<prefix>-${run.id}`, with a `timeout:` when it needs less than the `new` command's (a step without one gets the command's policy `timeout`, 180 s, as its deadline in place of `--call-timeout`'s 10 s; a step `timeout` longer than the command's, or a deadline longer than `time_limits.max_call`, 180 s, is refused with TIME-13). Expect `$.exit_code`, the `<name> project has been successfully created.` line, and `excludes: { $.stdout_text: [warning, Error] }`: gopamin exits 0 when `go mod tidy` fails and only prints a warning. `proctor/env/gopamin.sh` runs the instance's build in its `work/` folder with `GOPROXY=off`, `GOSUMDB=off` (Go checks new modules against sum.golang.org even with `GOPROXY=off`), `GOTOOLCHAIN=local`, the shared cache and `GOPAMIN_NO_UPDATE_CHECK=1`.
- **Add the shape to `env/shapes.txt`** in the same change. Go selects other module versions for each combination, so a shape that isn't listed can fail offline with `module lookup disabled by GOPROXY=off`.
- **Use lower-case scenario, table and case ids.** `${run.id}` is `<run hex>-<scenario id>`, and gopamin lower-cases the folder but not the module path, so `-n hello-${run.id}` with an id like `BAS-004` makes a folder the specification can't name on Linux; macOS's case-insensitive disk hides the mismatch.
- **Read what was generated:** `work` prints `{"entries": [...]}` of the work folder; `tree <folder>` prints `{"exists", "git", "files": {"<path>": "file"}}` (every file outside `.git`, a symbolic link as `"symlink"`, so `keys` pins a whole tree and `present`/`absent` single files; quote names with dots or slashes, `"$.stdout_json.files['go.mod']"`); `read <folder> <path>` prints one file. `new` is an act and these are its state check (EXE-07), all on the target `projects`.
- **Read a generated file as JSON** (Proctor's matchers see only JSON output): `generate-yaml <folder> <path>` (compose, `.go-arch-lint.yml`, CI files, `openapi.yaml`; it refuses YAML it can't read rather than guess), `generate-env <folder>` (`.env` as `{"NAME": "value"}`), `generate-gomod <folder>` (`{"module", "go", "direct", "indirect"}`), `generate-make <folder>` (`{"targets", "variables"}`) and `generate-dockerfile <folder>` (`{"syntax", "instructions"}`). `generate-gofmt <folder>` runs `gofmt -l` with prepare's Go (`{"go_files", "unformatted"}`), and `generate-vet <folder>` runs `go vet ./...` offline with `go.mod` read-only, `GOENV=off` and its own build cache `$TMPDIR/gopamin-proctor/gocache` (`timeout: 180s`: about 1 s warm, up to a minute for a cgo or OTel shape cold; vet compiles the project but runs none of it). These readers, `read` and `tree` too, run on the host in CI against what the tested gopamin wrote (`generate-vet` runs in the sandbox there), so `generate-common.sh` makes them exit 2 on a symbolic link: the path readers on any link in the project folder or the path, `generate-gofmt` and `generate-vet` on anything in the project but files and folders, and `generate-vet` also on a `go.mod` with more than `module`, `go` and `require` lines. Proctor has no way to write a literal `${` in an expected value, so match compose's `${VAR}` texts with `matches` and `\$\{VAR\}`. `specs/generate-*.yaml` (types, frameworks, data, options: four files so `--instances` can share them out) pin whole trees with `keys` only for the four types and the every-option shape; the other scenarios name the files a flag adds or removes, so a new common file means editing five scenarios, not thirty.
- **Clean up:** every scenario that generates ends with a `cleanup:` step `remove <folder>`. The invariant `work-folder-empty` checks the work folder is empty after each scenario and turns a leaking scenario into ERROR `left_state_behind`.
- **Add a command:** declare it under `drivers.cli.policy.commands`, with `env: [GOPAMIN_PROCTOR_HOME]` and `kind`. A gopamin subcommand goes through `program: proctor/env/gopamin.sh` with fixed `args`; any other reader is a script in `proctor/env/` that sources `project.sh`, with `dir: proctor`, and follows the two rules in [CI](#ci). An observe program must sit in this protected folder, and Proctor treats each step argument that names a file relative to `dir` as one the command reads and refuses it in an unprotected folder (CLI-04, at `run` only), so `read hello-x go.mod` from the repository root would be refused for gopamin's own `go.mod`. Every declared command must be used (CLI-01), an act needs `targets` and a later read, and an observe step needs an assertion beyond `$.exit_code` (EXE-03).
- **Refusals (`specs/validation.yaml`):** give every flag but the one under test a valid value, so only that rule stops the write; expect exit 1, the exact stdout line and empty stderr; put a `work` step before the act that expects `entries: []` and `save`s `$.stdout_text`, and follow the act with the same `work` step expecting that saved listing too (the act's state check: Proctor counts a read only when it is tied to the act, here by the saved value, so a listing an earlier run left can't pass it), and a cleanup `remove` with `unless_passed: <that step>`, so a break leaks nothing into later scenarios. Proctor tables can't hold these: a row is one step, so an act row has no later read (EXE-07). A `-a jwt` generation prints the demo password: `save` it with `secret: true` so it is `[redacted]` in the report.
- **Edge helpers** (`specs/edges.yaml`): `seed <name> dir|file|symlink` puts something where a project would go, and `stat <name>` prints `{"type", "link", "text"}` for it without following a link. `new-nocache` runs `gopamin new` with an empty module cache of its own, so `go get` fails offline and the rollback runs; its shape stays out of `env/shapes.txt`. `update-check <switch> <gopamin args>` runs gopamin with only that one of `CI`, `GITHUB_ACTIONS` and `GOPAMIN_NO_UPDATE_CHECK` set (`NAME=VALUE`, or `-` for none) and `HTTPS_PROXY` at a local listener that never answers (it needs `perl`), and adds `proxy: <request line>` or `proxy: no request` to stderr; the cli driver can't set a variable per step, hence the argument.
- `proctor validate` names a feature the files use that `requires.features` leaves out (INT-22). Don't pin a value that changes on purpose, such as the release version: `bas-001` checks only that `gopamin version` prints `vMAJOR.MINOR.PATCH`, and `release.yml` checks the number against the tag, so a version bump changes nothing in `proctor/` and needs no `review-override`.

### Show a scenario catches a break

Never break the real checkout. Copy it, break gopamin in the copy, and run the scenario there:

```sh
d=$(mktemp -d /tmp/gopamin-break-XXXXXX)
git ls-files -co --exclude-standard | tar -cf - -T - | tar -xf - -C "$d"
cd "$d" && git init -q && git add -A && git -c user.name=x -c user.email=x@x commit -qm base
sed -i.bak 's/Gopamin CLI Version: %v/Gopamin CLI version %v/' internal/commands/version.go && rm internal/commands/version.go.bak
sh proctor/env/run.sh 1 --only bas-001   # expect FAIL
```

Afterwards delete the copy and its build folder, `$TMPDIR/gopamin-proctor/<checksum of the copy's path>/` (prepare prints it); leave the shared `modcache`.

### CI

`.github/workflows/proctor.yml` (Proctor) runs the suite with `proctor run --authoritative --github-event --base-environment` on every pull request to `main` (opened, pushed, reopened, labeled or unlabeled) and every push to it. Each job that runs Proctor installs it with Proctor's `setup-proctor` action, which checks the release's signed provenance and checksums: the newest release of the series in `PROCTOR_SERIES` (`"0.8"`, the same as `requires.proctor`), and in the verdict job the exact version the run job installed. Moving to another series is one pull request that changes both. `--github-event` takes the base, or the pull request's head, from the job's event. Authoritative mode checks one instance, `gopamin-1`, and `--base-environment` has Proctor start it with the base commit's `prepare.sh`, `up.sh` and `down.sh`, copied outside the checkout, unless the run has an approved head (below):

- **Proctor approval** (`contents: read`, `actions: read`, `pull-requests: read`) counts the protected changes and finds the approved head, running nothing from the commits. On a pull request, `proctor ci approval --label review-override --owner bezmoradi` gives the head as approved once the owner added the label after the latest push. On a push to `main`, `proctor diff --github-event` counts the protected changes, and the pushed commit is the approved head: `main` takes changes only through pull requests that passed Proctor verdict and the Workflow guard.
- **Proctor build** (`contents: read`) runs `proctor/env/ci-build.sh`: prepare with the network on, then gopamin's static linux build and the module cache that generates every shape offline, packed into the artifact `proctor-subject`.
- **Proctor run** (`contents: read`, `id-token: write`) unpacks `proctor-subject` and runs Proctor with `--environment-var GOPAMIN_CI_SUBJECT=<that folder>` and `SANDBOX_BASE_IMAGE`, and with `--approved-head` when the approval job found one. With `GOPAMIN_CI_SUBJECT` set, `prepare.sh` does nothing, `up.sh` runs `ci-up.sh` and `down.sh` runs `ci-down.sh`. `ci-up.sh` builds an image of the base pinned by digest (with a C compiler, for cgo), the Go `go.mod` names and that build, and gives `gopamin-1` a `bin/gopamin` that runs `bin/sandbox`, which runs gopamin only in that image, with no network, a read-only root, no capabilities, the runner's user, the module cache read-only, `GOSUMDB=off` as locally, and only `work/` writable; and the binding, with the image's digests and `bin/sandbox` as the cli driver's `wrapper`, so every command runs in the sandbox. It reads only the `go` line of the tested `go.mod` (through `PROCTOR_CHECKOUT`) and runs nothing of the tested commit on the host. `ci-down.sh` removes the sandbox's containers, image and volume.
- **Proctor verdict** (no permissions), the check to require, runs `proctor report verdict`: every job succeeded, and this attempt's report is a passing authoritative one of the Proctor version the run job installed, for this commit and attempt, with a verified workflow identity, the protected-change count the approval job found, no changed protected file that `.github/CODEOWNERS` at the base leaves without an owner, and every proof the cli driver reports proven but `cli/sandbox`, which no custom wrapper can prove (`--allow-unproven cli/sandbox`). It doesn't read the owner's label itself: the Workflow guard (below) fails a pull request that changes `proctor/` or `.github/` without it, and the run fails one that makes a protected change without it, since the cli commands then start only with `--approved-head` (INT-23).

So a change to `proctor/env/`'s environment scripts takes effect once it is on `main`, or on a pull request once the owner's label makes its head the approved head: `--base-environment` then takes the environment from the tested commit (`trust.environment: approved_head`), so the label also lets the pull request's own environment scripts run on the runner. A push to `main` always runs the pushed commit's own environment. The cli commands and their scripts come from the tested commit. Proctor needs `.github/CODEOWNERS` and `environment` in `proctor/proctor.yaml` at the base (INT-11, ENV-07), so they must reach `main` before the first pull request that runs this workflow. Two rules keep a script in `proctor/env/` working in that sandbox, and the CI host safe from what gopamin generates:

- **A script that runs gopamin, or compiles what it generated,** runs `$GOPAMIN_PROCTOR_HOME/bin/gopamin` (as `gopamin.sh` does), or it runs outside the sandbox. If it needs something beside gopamin in its network or files (a local listener, a module cache of its own) or compiles the project (`generate-vet.sh`), it sources `ci-sandbox.sh` right after `set -eu`: in CI that runs the whole script again in the sandbox, where `$GOPAMIN_PROCTOR_HOME` has the same `bin/gopamin`, `go.env` and `work/`, the rest of that folder and `/tmp` are the container's own, and the network is loopback only. Only `generate-vet.sh` gets a writable build cache there (a volume at `$TMPDIR/gopamin-proctor/gocache`), so gopamin can't plant entries in it.
- **A script that reads a generated project** runs on the host and follows no symbolic link out of it: source `generate-common.sh` and use `no_link_path` for one file, `no_links` before a tool walks the folder, or report a link as a link, as `tree.sh` (`"symlink"`) and `edges-stat.sh` do; `tree.sh` also refuses a name with a newline, which would forge an entry in its one-name-per-line pass.

Two more checks run on every pull request:

- **Workflow guard** (`.github/workflows/workflow-guard.yml`) fails a pull request that changes `.github/`, `scripts/`, `proctor/`, `.gitattributes`, `.gitmodules`, `.lfsconfig` or a `CODEOWNERS` file at the root or in `docs/` until the owner (`bezmoradi`; nobody else's labeling counts) adds the `review-override` label after its latest push; a later push needs the label added again. A `pull_request` run uses the pull request's own copy of those files, so such a change could make its own checks pass: the guard runs on `pull_request_target`, the base branch's copy, and only reads the pull request's files, labels, events and runs through the API, checking out and running nothing from it. So a change to the guard takes effect once it is on `main`.
- **Linked issue** (`.github/workflows/pull-requests.yml`) fails a pull request whose description doesn't close an issue (`Closes #12`); editing the description runs it again. Dependabot's pull requests pass: GitHub sets the author's login, so nobody else can claim `dependabot[bot]`.

## Conventions

- **Echo is on v5 on purpose.** Don't move it back to v4; raise the trade-offs before any other major-version bump.
- **Transport types live in the adapters.** API request/response and error types belong in `internal/adapters/api` (or a handler package), never in `internal/core`; domain entities carry no `json` tags.
- **Compose images are pinned to series tags** (`postgres:17`, `rabbitmq:4.4-management`, ...), never `:latest`. Kafka runs `apache/kafka` in KRaft mode, with no ZooKeeper.
- **Correctness beats compatibility.** Fix a mismodeled concept properly even when that changes the CLI or the generated code; generated projects are one-shot, so there is no upgrade path to protect.

## Version Management

Version is defined in `internal/commands/constants.go` (keep the `VERSION = "v…"` form: releases up to v1.2.0 read it from `main` for their update check, and the release workflow and `scripts/release.sh` read it too).

Releases come from `.github/workflows/release.yml`; `docs/development.md` ("Releasing") lists the owner's steps. Bump `VERSION` on `main`, then the owner pushes a tag `vX.Y.Z` on that commit. The workflow refuses a tag pushed by anyone else, not on `main`, or not equal to `VERSION`; runs `scripts/release.sh`, which builds `gopamin-<version>-<os>-<arch>.tar.gz` for linux and darwin on amd64 and arm64 (`CGO_ENABLED=0 go build -trimpath`; each holds `gopamin`, `LICENSE`, `NOTICES.txt` and a `SHA256SUMS` of them), the third-party notices, a `SHA256SUMS`, and `install.sh` rendered from `scripts/install.sh` by `scripts/release-install.sh` with the version and the archives' SHA-256 sums; checks them (the linux/amd64 `gopamin version` must print the tag); signs build provenance with `actions/attest`; and drafts the release. The owner publishes the draft. `scripts/install.sh` is POSIX `sh`, refuses to run unrendered, and needs curl, tar, sha256sum or shasum, git and Go (`gopamin new` runs Go): Go 1.27.3 or later, or Go 1.21 or later when `go env GOTOOLCHAIN` is `auto` or `<name>+auto`, so Go switches to the go1.27.3 that generated `go.mod` files require (it then prints a note, not a stop; `local`, `path`, `<name>+path` and a bare `<name>` can't download, so they need 1.27.3); it installs into `${GOPAMIN_INSTALL_DIR:-$HOME/.local/bin}`. It has no switch to download from anywhere but the release: to try it locally, edit the `base=` line in a copy of a rendered script.

`gopamin new` runs an **advisory, timed** update check (`internal/commands/version-checker.go`) against `https://api.github.com/repos/bezmoradi/gopamin/releases/latest`, which announces only a published release, the one `install.sh` installs (the Go module proxy would see a tag before its release is published). It sends `User-Agent: gopamin/<VERSION>`, reads at most 1 MiB, ignores a draft or prerelease, and prints a hint only when `tag_name` is `vMAJOR.MINOR.PATCH` and newer than `VERSION` (semver): the install command pointed at the running binary's folder, `go install …@<tag>`, and how to stop the check. It **never blocks** (3 s for the whole request), silently skips on any error, timeout or non-200, and is off when `GOPAMIN_NO_UPDATE_CHECK`, `CI` or `GITHUB_ACTIONS` is set. `version`/`help`/completion never run it.

Generated projects' `go` directive is pinned by the `generatedGoVersion` constant in `internal/scaffolder/scaffolder.go` (keep it in lockstep with this repo's `go.mod`). Their runtime modules are pinned in `internal/scaffolder/versions.go` (`modulePins`); bump them deliberately and re-run a generated cross-section (build, vet, test, lint, arch-check, govulncheck) before releasing.

`.github/rulesets/main.json` and `tags.json` are the rulesets applied on GitHub: on main, no deletion or force push, every change through a pull request merged by squash, and the `claude-review`, `Linked issue`, `Workflow guard` and `Proctor verdict` checks passing on a branch that is up to date with main, with no bypass; `v*` tags can be created, moved or deleted only by repository admins. Change them on GitHub and here together.
