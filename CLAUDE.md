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
scripts/release.sh 1.5.0 /tmp/gopamin-dist

# Run commands
gopamin version
gopamin new -h
gopamin new -n my-app -t api -d mysql
gopamin new -n my-app -t api -p graphql -d mysql
# an API that also produces/consumes events and owns a database:
gopamin new -n my-app -t api -b kafka -d postgres
# a broker-driven worker that persists what it consumes:
gopamin new -n my-worker -t worker -b kafka -d postgres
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

**Data-driven generation**: The scaffolder keeps the *variation* between project types / API styles / databases / brokers as plain recipe data and shares the build logic. The flow is:
1. CLI parses flags → `Project` struct created. The project goes in a new folder named `Project.Binary()` (so `-n github.com/you/repo` gives `repo/`), or in the folder `--dir` names, which `TargetDirProblem` accepts only when it doesn't exist or holds nothing but `.git` (`target.go`). `Year` and `Author` (`git config user.name` read in that folder, empty when unset) fill the generated LICENSE, which keeps `<YOUR_NAME>` without an author
2. `generate` creates a `generator` (sticky first error, collected modules) and `buildersMap[ProjectType]` dispatches to `buildAPI` / `buildWebApp` / `buildWorker` / `buildHelloWorld` (`builder.go`)
3. That build function reads its recipe (e.g. `apiRecipes[APIStyle]`), emits its own files and its `.env`/README parts; `buildDatabase(g, db)` emits the repository stack; `buildCommon(g)` then emits everything the types share (the slog logger, broker, otel/auth/openapi, `.env`, README, Makefile, compose, `configs`, lint configs, and a Dockerfile; a hello-world gets only `cmd/<binary>/main.go`, README, AGENTS.md, Makefile and the lint configs)
4. `fileGenerator` renders each template, runs `go/format.Source` on `.go` output (so generated code is always `gofmt`-clean), then writes the file; every failure, including an unknown template key and Go that doesn't parse, is returned as an error
5. External commands run (git init, skipped when `--dir` already has a `.git`; `go mod init` pinned to `generatedGoVersion`; `go get module@version` from `modulePins` in `versions.go`, never `-u`, plus the `securityFloor` transitive pins, skipped when the project requests no modules, as a hello-world doesn't; `go mod tidy`). When any of them fails, `go mod tidy` included, the partial project is rolled back and `gopamin new` exits 1: a folder gopamin created is removed, while an existing `--dir` folder keeps itself and any `.git` it had, losing only what gopamin wrote.

(There is no `director`/builder-interface ceremony — those were removed in favor of the recipe tables.)

**Template Registry**: `internal/templates/main.go` embeds every template in one `embed.FS` and maps each key to `{src, out}` (`registry`); `Lookup(key)` returns the content and output path, or an error for an unknown key. The `api/`, `common/`, `database/`, `hello-world/`, `microservice/` and `web-app/` directories are template data, not Go packages. Templates that render to the same path (`.env`, `README.md`, `Makefile`) are concatenated in the order the builder lists them. Keys in `verbatim` (`templates.Verbatim`: the gRPC `user.pb.tmpl` and `user.connect.tmpl`) are generator output copied byte for byte, never parsed as templates; they hold no module path (the `.proto` has no `go_package`; `buf.gen.yaml` passes it as an `M` option), so the same bytes fit every project. After changing `user.proto`, the Connect or protobuf pin, or `buf.gen.tmpl`, regenerate them: generate a `-p grpc` project, run `make generate` in it, and copy its two files over the templates; `templates_test.go` checks that `buf.gen.tmpl` runs the protoc-gen-go version named in `user.pb.tmpl`.

### Supported Configurations

- **Project Types** (`-t`): hello-world, web-app, api, worker
- **API style** (`-p`, `--api-style`): rest, graphql, grpc — optional for api (default rest), refused for every other type. Every api and web-app runs on the standard library's `net/http`; there is no framework choice. Handlers live in `internal/adapters/handlers/rest`, `.../graphql`, `.../grpc` or, for a web-app, `.../web` (`Project.Handlers()`). `grpc` is served by ConnectRPC (`connectrpc.com/connect/v2`) as ordinary `http.Handler`s on the same mux and port as `/healthz`: the server enables cleartext HTTP/2 (`http.Protocols`), and one handler speaks gRPC, gRPC-Web and Connect's HTTP+JSON. Its schema is `proto/user/v1/user.proto`; the generated `user.pb.go`/`user.connect.go` (`internal/adapters/proto/user/v1`, arch component `proto`) ship prebuilt, since `gopamin new` can't run buf offline, and the project's `make generate` regenerates them with pinned buf and plugins. `/healthz`/`/readyz` stay, plus `grpc.health.v1` on the same checks; reflection only with `GRPC_REFLECTION=true`; `-a jwt` is a Connect interceptor (`auth.Interceptor`); `-o otel` uses otelconnect on the RPC route
- **Message Brokers** (`-b`): kafka, rabbitmq, redis — required for worker, optional for api/web-app
- **Databases** (`-d`): mysql, postgres, sqlite, mongodb, cassandra, dynamodb — optional for api/web-app/worker, refused for hello-world (a plain `cmd/<binary>/main.go` that logs one line with `log/slog`). Each is one URL key in `.env` (`POSTGRES_URL`, `MYSQL_URL`, `SQLITE_DB_URL`, `MONGODB_URI` + `MONGODB_NAME`, `CASSANDRA_URL`, `DYNAMODB_URL` + region/keys); the other `<DB>_*` keys configure only the compose container
- **Logging**: every project but hello-world logs through the `shared.Logger` port (`Info/Warn/Error(ctx, msg, args...)`) and its one `log/slog` adapter, to stdout only; there is no logger flag. With `-o otel` the adapter adds the active span's `trace_id` and `span_id` to each line, and otelhttp starts a new trace per request (`WithPublicEndpointFn`), keeping a caller's `traceparent` only as a link, as otelconnect already does for gRPC
- **CI** (`-c`): github, gitlab — optional (omit for none); emits a build/`make lint`/`make arch-check` pipeline (`.github/workflows/ci.yml` or `.gitlab-ci.yml`)
- **Auth** (`-a`): jwt — optional, api only; bearer-token middleware on every app route plus a demo `POST /login` (`internal/adapters/handlers/auth`, `cmd/<binary>/hashpassword`, a `JWT_*`/`AUTH_*` block in `.env`)
- **Observability** (`-o`): otel — optional for api/web-app/worker; OpenTelemetry traces and runtime metrics over OTLP (`internal/adapters/observability`, an `OTEL_*` block, a collector service in compose)
- **OpenAPI** (`-s`): swagger — optional, REST api only; a templated `openapi.yaml` plus Swagger UI at `/swagger`

A `worker` is a broker-driven service with no HTTP server. An `api`/`web-app` given a `-b` broker emits a producer (publishes `user.created`/`user.updated`/`user.deleted` domain events on writes, via an `EventPublisher` port + the service's `WithPublisher`) **and** a consumer loop running alongside the HTTP server (one binary, shared core, graceful shutdown; a consumer failure stops the server and exits 1). `redis` is **not** a database — it's a cache/broker, offered only via `-b`.

Events: the core owns `domain.Event`; `internal/adapters/events` (arch component `events`) owns the wire format, a versioned JSON envelope with a UUID id, and `events.NewPublisher(broker)` implements the port. Broker adapters only move bytes (`Produce`, `Consume(ctx, func(ctx, []byte) error)`), commit/ack after the handler succeeds and retry a failing handler with backoff, forever; a handler error wrapped in `events.Permanent` (a body that isn't an envelope, a worker's invalid name, a worker handler panic) instead moves the message to a dead-letter `<topic|queue|stream>-dlq` with the error and acks it (the adapters check it by interface, `Permanent() bool`, so `brokers` never imports `events`). Every broker is at-least-once and every service gets every event: Kafka reads as consumer group `KAFKA_GROUP_ID`; RabbitMQ publishes to a durable fanout exchange `RABBITMQ_EXCHANGE` and each service consumes its own durable queue `RABBITMQ_QUEUE` bound to it (confirms, manual ack; the dead-letter queue is declared and published to by the adapter, never a queue argument, which would fail on an existing queue); Redis uses a stream `REDIS_STREAM` read by consumer group `REDIS_GROUP` (`XACK` after the handler, `XAUTOCLAIM` after two minutes for entries a stopped replica left, `MAXLEN ~ 100000`). Topic, exchange and stream default to `<slug>-users`, group and queue to `Project.Slug()`. Kafka, RabbitMQ and Redis each have a `*_TLS` switch (off for the local containers), as does Cassandra. With `-o otel` the envelope carries the producer's `traceparent`, and consumers start their span from it (`Envelope.Context`). A worker with a database persists `user.created` via `CreateOnce(eventID, name)` (worker-only port method `InsertOnce`; SQL/Mongo use a unique `event_id` column/index, Cassandra/DynamoDB key by the event id), so redeliveries don't duplicate rows.

**Combination matrix** — the validators (`internal/commands/validators.go`, which read the allowed values from the recipe tables via `scaffolder.ProjectTypes()`/`APIStyles()`/`Brokers()`/`Databases()`/`CIs()`) accept **134** distinct flag combinations of `gopamin new -t <type> -p <api-style> -b <broker> -d <database> -n <name>`, counting an api without `-p` as `-p rest`. Rules: `-p` is optional for api (default rest) and rejected for the other types; `-b` is required for worker, optional for api/web-app and rejected for hello-world; `-d` is optional for api/web-app/worker and rejected for hello-world. Selection is orthogonal — every API style pairs with any broker (or none) and any database (or none).

| Type (`-t`) | API style (`-p`) | Broker (`-b`) | Database (`-d`) | = Combos |
|------|------|------|------|------|
| hello-world | none | none | none | 1 |
| api | rest, graphql, grpc (3) | none + any of 3 = 4 | none + any of 6 = 7 | 84 |
| web-app | none | none + any of 3 = 4 | none + any of 6 = 7 | 28 |
| worker | none | any of 3 (required) = 3 | none + any of 6 = 7 | 21 |
| **Total** | | | | **134** |

The 6 databases (`-d`): mysql, postgres, sqlite, mongodb, cassandra, dynamodb. The 3 brokers (`-b`): kafka, rabbitmq, redis. The 134 counts what the validators *accept* — a representative cross-section is build-tested. Recompute when adding an API style, broker or database.

The optional `-c` (CI: none/github/gitlab) is an **orthogonal, combination-invariant** dimension: it multiplies the accepted total by 3 (→ **402**) but the generated pipeline is identical regardless of type/API style/broker/database, so only one CI-on project per platform needs build-testing. The table above is left at 134 (the structural matrix) since `-c` adds nothing structural. `-a`, `-o` and `-s` are left out of the count too; test them on a few shapes each.

### Recipe & dispatch tables (in `internal/scaffolder/`)

- `buildersMap` - project type → build function (`buildAPI`, `buildWebApp`, `buildWorker`, `buildHelloWorld`)
- `apiRecipes` - API style (`rest`, `graphql`, `grpc`) → template-file keys + Go modules to `go get` (`buildWebApp` has one fixed file list)
- `databaseRecipes` - database → repository file, modules (consumed by `buildDatabase`)
- `workerRecipes` - broker → modules (also used to fetch the broker module when api/web-app add `-b`)
- `Project.HasCompose()` (in `internal/project`) - whether to emit the merged `docker-compose.yml` + `docker-*` make targets (a containerized database, a broker, or `-o otel`; sqlite is embedded). AGENTS.md uses the same method, so the docs can't drift from the files

To add an API style/database/broker, add one recipe entry (plus its templates) rather than a new builder struct. Docker artifacts are assembled from one conditional `common/files/docker-compose.tmpl` (services chosen by `.Database`/`.Broker`), so any database+broker combination merges into a single compose file. Every compose service has a healthcheck that passes only once clients can connect (except the OTel collector: its image has no shell or client to probe with, and the app doesn't wait for it), and `make docker-up` runs `docker compose up -d --wait`: generated apps fail fast at startup (a 5 s ping, one broker dial), so "healthy" must mean "ready". The RabbitMQ check is a TCP connect, never the Erlang CLI (run as root before the broker writes its cookie, the CLI writes one the broker can't read, and the broker exits). (The broker templates still live under `microservice/` with keys `*-microservice-*`, pending an internal cosmetic rename.) One `http-main` and one `http-server` template serve every api/web-app (REST, GraphQL, gRPC, web; with or without a database), one `worker-main` every worker. The REST, GraphQL and web handler packages return a plain `http.Handler` (`NewRouter` for REST/web, on a `net/http` `ServeMux`; `NewHandler` for GraphQL); the gRPC one returns a `userv1.UserServiceHandler` (`NewUserService`), which `server.Serve` registers on a Connect server. `server.Serve` mounts either behind the shared middleware chain, so no HTTP type lives in `internal/core`.

### Generated Project Structure (Clean Architecture)

Generated projects follow this layout:
- `cmd/<binary>/` - the entry point, in a folder named after the project (`Project.Binary()`: the module path's last element, lower-cased, skipping a `vN` major-version element and leading `.`, `_` or `-`), so Go names the binary after the project: a main package straight in `cmd/` makes `go build ./cmd` collide with the folder, `go install` produce a binary called `cmd`, and a hello-world's `go build ./...` fail. `main.go` has a `run() error` that first calls `configs.Load()`, so deferred `Close` calls run; plus `cmd/<binary>/server/` for api/web, whose `Serve(ctx, cfg, handler, logger, checks...)` returns errors; plus `cmd/<binary>/hashpassword` with `-a jwt`. Both sit under the binary's folder, so no project name collides with them. Registry output paths may hold `{{.Binary}}`, which `fileGenerator` replaces
- `internal/core/user/{domain,ports,services}` - the user aggregate: entities and events (an always-valid `domain.User`: private fields, `NewUser`/`Rename` validate, `ID()`/`Name()` read, repositories rebuild with `UnmarshalUser`; `domain.Event{Kind, UserID, Name}`), ports (repositories take a `domain.User`; `Update`/`Delete` return `domain.ErrUserNotFound`; constructors return errors), and `services.UserService` (`Update` is fetch, `Rename`, save)
- `internal/adapters/` - repositories (each `New(configs.Database)`/`Ping`/`Close`; `memory` when there is no `-d`), handlers (incl. `health` with readiness checks and `middleware`), loggers, brokers (bytes only, plus a `Ping` that `/readyz` runs for an api/web-app with `-b`), `events` (the envelope; `Decode` normalizes the id to the canonical UUID form), `observability`, `api`
- `internal/web/` - web-app only: HTML templates (incl. `error.html`) and CSS embedded via `//go:embed` (binary is self-contained)
- `migrations/` - relational only; SQLite also embeds it (`migrations/migrations.go`) and applies it at startup
- `configs/` - `Load()` reads `.env` (godotenv; the real environment wins) and checks every key into one `configs.Config` (sections `HTTP`, `Database`, `Broker`, `Auth`, present only for the chosen flags), returning every missing or malformed key in one error; repository, broker and auth adapters take their section, so nothing else calls `os.Getenv` (OTel reads its `OTEL_*` keys itself). `.env` (mode 0600, git-ignored) holds the generated secrets; `.env.example` is rendered from the same templates with `change-me` placeholders (`generator.envFile`) and is committed
- an `AGENTS.md` (agent/contributor guidance) at the project root

### Architecture Boundary Enforcement

**Every** generated project ships a `.go-arch-lint.yml` (template: `common/files/arch-lint.tmpl`) plus a `make arch-check` target (and `make check`: gofmt, vet, lint, arch-check) — including a hello-world, whose config has only the `cmd` component. This makes the Clean Architecture dependency rule (which AGENTS.md/README describe in prose) a *build-enforced* invariant via [go-arch-lint](https://github.com/fe3dback/go-arch-lint), pinned and invoked as `go run …@<version>` (never added to the generated `go.mod`; version lives in `makefile.tmpl` as `GO_ARCH_LINT_VERSION`).

Load-bearing decisions (all empirically verified against go-arch-lint **v1.19.3**, schema version 3 — do not change without re-verifying):
- **The component set is templated per project, not a static superset.** A component whose glob matches zero directories makes go-arch-lint exit 1, so `arch-lint.tmpl` declares only the components a given project actually has (guards on `.ProjectType`/`.IsREST`/`.IsGRPC`/`.Broker`/`.Database`; e.g. a hello-world has only `cmd`). Adapter *categories* still use combination-invariant globs (`handlers/*`, `repositories/*`, `loggers/*`, `brokers/*`), so the specific API style/db/broker needs no per-combo work — only whole-component presence varies.
- **`excludeFiles: ["^.*_test\\.go$"]`** — generated projects ship no tests, but a test a team adds may wire real adapters to the code under test; boundaries are enforced on the production import graph. (api/web-app without `-d` use `repositories/memory` at runtime.)
- **`deepScan: false`** — deepScan traces DI data-flow and misattributes `cmd`'s wiring as a phantom adapter→service edge.
- **`depOnAnyVendor: false`; vendors granted per-adapter via `anyVendorDeps`.** The core (domain/ports/services) is genuinely pure (zero third-party imports), so it gets **no** vendor grant — a driver/framework leaking into the core is a hard failure. `arch-check` greps the linter banner and refuses to pass if the base or vendor-import linter has been silently turned off (exits 0 while `Off`).

To add a new generated adapter *category* (a new top-level dir), add a matching component to `arch-lint.tmpl` — otherwise deny-by-default (`workdir: .`) makes `make arch-check` fail on the unattached package. Repositories, brokers and handlers may depend on `configs`.

## Dependencies

The CLI itself depends on:
- `github.com/spf13/cobra` - CLI framework
- `github.com/fatih/color` - Terminal colors
- `gopkg.in/yaml.v3` - test-only (validates the generated `.go-arch-lint.yml` in `templates_test.go`)

`github.com/joho/godotenv` is **not** a CLI dependency — it is `go get`-installed into *generated* projects (for `.env` loading), requested in `builder.go` for every project that gets `configs` (all but hello-world, whose `go.mod` has no requirements). (`promptui`/`readline` were dropped in the `ec0c90c` refactor and removed from `go.mod` by `go mod tidy` here.)

## Testing

The CLI has one test file on purpose: verify changes by generating real projects, not by adding CLI unit tests. Generated projects ship no tests, no `make test` target and no CI test step: don't add a `*_test.tmpl`.

`go test ./...` runs `internal/templates/templates_test.go` — a hermetic smoke test that (a) renders every template with **one** representative api shape and `go/parser`-parses the Go output (branches for other shapes — worker-only blocks, other databases/brokers — are checked only by generating projects) and (b) renders `.go-arch-lint.yml` across every project shape, YAML-parsing each and asserting no dependency rule references an undeclared component (no project generation, no network). This catches template-directive/Go-syntax errors and arch-config regressions fast. After changing templates or the scaffolder, also generate a few real projects and run `go build` and **`make check`** (gofmt, vet, golangci-lint, `arch-check`) on them (the YAML parse alone can't catch an empty-glob component or an unattached package — only real `go-arch-lint check` on the generated tree can).

For a change that reaches runtime (compose, adapters, `cmd/`), pick shapes that between them use every affected flag value and run them: `make docker-up`, `make migrate-up` for postgres/mysql, then the app or its image (AGENTS.md "Commands" says how to reach the compose services from the container), and drive it: `/healthz`, `/readyz`, a create/read/update/delete round trip, events consumed, a clean stop. Generate into a throwaway directory, give Docker resources unique names, and remove them afterwards (`make docker-down-rm-vol`).

## Proctor

`proctor/` specifies the CLI surface and the generated tree with [Proctor](https://github.com/bezmoradi/proctor)'s 0.24 series, through its `cli` driver. Proctor's `docs/` is the reference; `requires` in `proctor/proctor.yaml` names the release series (`proctor: "0.24"`).

Run it from the repository root, with `proctor` on `PATH` and the network on (prepare fetches modules):

```sh
sh proctor/env/run.sh        # proctor validate, then proctor run --instances 1
sh proctor/env/run.sh 3 --only bas-004 --report /tmp/gopamin-report.json
```

`proctor run` runs the environment itself (`environment:` in `proctor.yaml`):

- `env/prepare.sh` (once per run) builds gopamin from the checkout with the Go that `go.mod` names into `$TMPDIR/gopamin-proctor/<checksum of the checkout path>/bin`, then generates every shape in `env/shapes.txt` with `GOPROXY=off` and `GOSUMDB=off` against the module cache `$TMPDIR/gopamin-proctor/modcache`, which every checkout on the machine shares. Shapes that fail offline are generated again with the network on (and the default checksum database, so new modules are checked as they enter the cache), then offline again; any that still fail stop the run, with logs under `.../warm/`. It skips the shapes when nothing in `internal/`, `go.mod`, `go.sum` or `proctor/env/` changed since they last passed: about 2 s, against about 45 s on an empty cache.
- `env/up.sh` gives each instance `$PROCTOR_INSTANCE_DIR/{bin/gopamin, work/, go.env, binding.yaml}` and writes `GOPAMIN_PROCTOR_HOME=<that folder>` to `PROCTOR_ENV_FILE`; the binding passes it to the cli driver as `GOPAMIN_PROCTOR_HOME_env`. `env/down.sh` removes them. Proctor's logs are in `$TMPDIR/proctor-instances/gopamin/`: `checkouts/<checkout>/prepare.log`, and `<NN>/up.log` and `<NN>/down.log`, with the instance's number in two digits.

### Writing scenarios

- **Generate:** `cli.run` with `command: new` and the flags as `args`, named `<prefix>-${run.id}`, with a `timeout:` when it needs less than the `new` command's (a step without one gets the command's policy `timeout`, 180 s, as its deadline in place of `--call-timeout`'s 10 s; a step `timeout` longer than the command's, or a deadline longer than `time_limits.max_call`, 180 s, is refused with TIME-13). Expect `$.exit_code`, the `<name> project has been successfully created.` line, and `excludes: { $.stdout_text: [warning, Error] }`, so a stray warning or error line fails the step. `proctor/env/gopamin.sh` runs the instance's build in its `work/` folder with `GOPROXY=off`, `GOSUMDB=off` (Go checks new modules against sum.golang.org even with `GOPROXY=off`), `GOTOOLCHAIN=local`, the shared cache and `GOPAMIN_NO_UPDATE_CHECK=1`.
- **Add the shape to `env/shapes.txt`** in the same change. Go selects other module versions for each combination, so a shape that isn't listed can fail offline with `module lookup disabled by GOPROXY=off`.
- **Use lower-case scenario, table and case ids.** `${run.id}` is `<run hex>-<scenario id>`, and gopamin lower-cases the folder but not the module path, so `-n hello-${run.id}` with an id like `BAS-004` makes a folder the specification can't name on Linux; macOS's case-insensitive disk hides the mismatch.
- **Read what was generated:** `work` prints `{"entries": [...]}` of the work folder; `tree <folder>` prints `{"exists", "git", "files": {"<path>": "file"}}` (every file outside `.git`, a symbolic link as `"symlink"`, so `keys` pins a whole tree and `present`/`absent` single files; quote names with dots or slashes, `"$.stdout_json.files['go.mod']"`). Proctor doesn't expand `${run.id}` inside a bracketed key, so `files['cmd/x-${run.id}/main.go']` never matches and an `absent` on it passes without checking anything; match such a path in `tree`'s compact output instead: `contains: { $.stdout_text: ['"cmd/x-${run.id}/main.go":"file"'] }`, or `excludes` with the quoted path. The entry point sits in `cmd/<name>/`, so every scenario that names it does this; `read <folder> <path>` prints one file. `new` is an act and these are its state check (EXE-07), all on the target `projects`.
- **Read a generated file as JSON** (Proctor's matchers see only JSON output): `generate-yaml <folder> <path>` (compose, `.go-arch-lint.yml`, CI files, `openapi.yaml`; it refuses YAML it can't read rather than guess), `generate-env <folder>` (`.env` as `{"NAME": "value"}`), `generate-gomod <folder>` (`{"module", "go", "direct", "indirect"}`), `generate-make <folder>` (`{"targets", "variables"}`) and `generate-dockerfile <folder>` (`{"syntax", "instructions"}`). `generate-gofmt <folder>` runs `gofmt -l` with prepare's Go (`{"go_files", "unformatted"}`), and `generate-vet <folder>` runs `go vet ./...` offline, then prints `{"packages": <count>}`, the packages `go list ./...` finds, so a project vet had nothing to check in can't pass, with `go.mod` read-only, `GOENV=off` and its own build cache `$TMPDIR/gopamin-proctor/gocache` (`timeout: 180s`: about 1 s warm, up to a minute for an OTel shape cold; vet compiles the project but runs none of it). These readers, `read` and `tree` too, run on the host in CI against what the tested gopamin wrote (`generate-vet` runs in the sandbox there), so `generate-common.sh` makes them exit 2 on a symbolic link: the path readers on any link in the project folder or the path, `generate-gofmt` and `generate-vet` on anything in the project but files and folders, and `generate-vet` also on a `go.mod` with more than `module`, `go` and `require` lines. Proctor has no way to write a literal `${` in an expected value, so match compose's `${VAR}` texts with `matches` and `\$\{VAR\}`. `specs/generate-*.yaml` (types, styles, data, options: four files so `--instances` can share them out) pin whole trees with `keys` only for the four types and the every-option shape; the other scenarios name the files a flag adds or removes, so a new common file means editing five scenarios, not thirty.
- **Clean up:** every scenario that generates ends with a `cleanup:` step `remove <folder>`. The invariant `work-folder-empty` checks the work folder is empty after each scenario and turns a leaking scenario into ERROR `left_state_behind`.
- **Add a command:** declare it under `drivers.cli.policy.commands`, with `env: [GOPAMIN_PROCTOR_HOME]` and `kind`. A gopamin subcommand goes through `program: proctor/env/gopamin.sh` with fixed `args`; any other reader is a script in `proctor/env/` that sources `project.sh`, with `dir: proctor`, and follows the two rules in [CI](#ci). An observe program must sit in this protected folder, and Proctor treats each step argument that names a file relative to `dir` as one the command reads and refuses it in an unprotected folder (CLI-04, at `run` only), so `read hello-x go.mod` from the repository root would be refused for gopamin's own `go.mod`. Every declared command must be used (CLI-01), an act needs `targets` and a later read, and an observe step needs a claim that a run printing nothing would fail, such as an `equal` on a `$.stdout_json` field or a `contains` on `$.stdout_text`: `$.exit_code`, an empty `$.stdout_text`, `excludes` and `absent` don't count (EXE-03).
- **Refusals (`specs/validation.yaml`):** give every flag but the one under test a valid value, so only that rule stops the write; expect exit 1, the exact stdout line and empty stderr; put a `work` step before the act that expects `entries: []` and `save`s `$.stdout_text`, and follow the act with the same `work` step expecting that saved listing too (the act's state check: Proctor counts a read only when it is tied to the act, here by the saved value, so a listing an earlier run left can't pass it), and a cleanup `remove` with `unless_passed: <that step>`, so a break leaks nothing into later scenarios. Proctor tables can't hold these: a row is one step, so an act row has no later read (EXE-07). A `-a jwt` generation prints the demo password: `save` it with `secret: true` so it is `[redacted]` in the report.
- **Edge helpers** (`specs/edges.yaml`): `seed <name> dir|file|symlink` puts something where a project would go, and `stat <name>` prints `{"type", "link", "text"}` for it without following a link. `new-nocache` runs `gopamin new` with an empty module cache of its own, so `go get` fails offline and the rollback runs; its shape stays out of `env/shapes.txt`. `update-check <switch> <gopamin args>` runs gopamin with only that one of `CI`, `GITHUB_ACTIONS` and `GOPAMIN_NO_UPDATE_CHECK` set (`NAME=VALUE`, or `-` for none) and `HTTPS_PROXY` at a local listener that never answers (it needs `perl`), and adds `proxy: <request line>` or `proxy: no request` to stderr; the cli driver can't set a variable per step, hence the argument.
- `proctor validate` refuses files written for another series than `requires.proctor` names (INT-22). Don't pin a value that changes on purpose, such as the release version: `bas-001` checks only that `gopamin version` prints `vMAJOR.MINOR.PATCH`, and `release.yml` checks the number against the tag, so a version bump changes nothing in `proctor/` and needs no `review-override`.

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

`.github/workflows/proctor.yml` (Proctor) runs the suite with `proctor run --authoritative --github-event` on every pull request to `main` (opened, pushed, reopened, labeled or unlabeled) and every push to it. Each job that runs Proctor installs it with Proctor's `setup-proctor` action, which checks the release's signed provenance and checksums: the newest release of the series in `PROCTOR_SERIES` (`"0.24"`, the same as `requires.proctor`), and in the verdict job the exact version the run job installed. Moving to another series is one pull request that changes both. `--github-event` takes the base, or the pull request's head, from the job's event. Authoritative mode checks one instance, `gopamin-01`, and always starts it with the base commit's `prepare.sh`, `up.sh` and `down.sh`, copied outside the checkout, unless the run has an approved head (below):

- **Proctor approval** (`contents: read`, `actions: read`, `pull-requests: read`) counts the protected changes and finds the approved head, running nothing from the commits. On a pull request, `proctor ci approval --label review-override --owner bezmoradi` gives the head as approved once the owner added the label after the latest push. On a push to `main`, `proctor diff --github-event` counts the protected changes, and the pushed commit is the approved head: `main` takes changes only through pull requests that passed Proctor verdict and the Workflow guard.
- **Proctor build** (`contents: read`) runs `proctor/env/ci-build.sh`: prepare with the network on, then gopamin's static linux build and the module cache that generates every shape offline, packed into the artifact `proctor-subject`.
- **Proctor run** (`contents: read`, `id-token: write`) unpacks `proctor-subject` and runs Proctor with `--environment-var GOPAMIN_CI_SUBJECT=<that folder>` and `SANDBOX_BASE_IMAGE`, and with `--approved-head` when the approval job found one. With `GOPAMIN_CI_SUBJECT` set, `prepare.sh` does nothing, `up.sh` runs `ci-up.sh` and `down.sh` runs `ci-down.sh`. `ci-up.sh` builds an image of the base pinned by digest (with a C compiler, for cgo), the Go `go.mod` names and that build, and gives `gopamin-01` a `bin/gopamin` that runs `bin/sandbox`, which runs gopamin only in that image, with no network, a read-only root, no capabilities, the runner's user, the module cache read-only, `GOSUMDB=off` as locally, and only `work/` writable; and the binding, with the image's digests and `bin/sandbox` as the cli driver's `wrapper`, so every command runs in the sandbox. It reads only the `go` line of the tested `go.mod` (through `PROCTOR_CHECKOUT`) and runs nothing of the tested commit on the host. `ci-down.sh` removes the sandbox's containers, image and volume.
- **Proctor verdict** (no permissions), the check to require, runs `proctor report verdict`: every job succeeded, and this attempt's report is a passing authoritative one of the Proctor version the run job installed, for this commit and attempt, with a verified workflow identity, the protected-change count the approval job found, no changed protected file that `.github/CODEOWNERS` at the base leaves without an owner, and every proof the cli driver reports proven but `cli/sandbox`, which no custom wrapper can prove (`--allow-unproven cli/sandbox`). It doesn't read the owner's label itself: the Workflow guard (below) fails a pull request that changes `proctor/` or `.github/` without it, and the run fails one that makes a protected change without it, since the cli commands then start only with `--approved-head` (INT-23).

So a change to `proctor/env/`'s environment scripts takes effect once it is on `main`, or on a pull request once the owner's label makes its head the approved head: the run then takes the environment from the tested commit (`trust.environment: approved_head`), so the label also lets the pull request's own environment scripts run on the runner. A push to `main` always runs the pushed commit's own environment. The cli commands and their scripts come from the tested commit. Proctor needs `.github/CODEOWNERS` and `environment` in `proctor/proctor.yaml` at the base (INT-11, ENV-07), so they must reach `main` before the first pull request that runs this workflow. Two rules keep a script in `proctor/env/` working in that sandbox, and the CI host safe from what gopamin generates:

- **A script that runs gopamin, or compiles what it generated,** runs `$GOPAMIN_PROCTOR_HOME/bin/gopamin` (as `gopamin.sh` does), or it runs outside the sandbox. If it needs something beside gopamin in its network or files (a local listener, a module cache of its own) or compiles the project (`generate-vet.sh`), it sources `ci-sandbox.sh` right after `set -eu`: in CI that runs the whole script again in the sandbox, where `$GOPAMIN_PROCTOR_HOME` has the same `bin/gopamin`, `go.env` and `work/`, the rest of that folder and `/tmp` are the container's own, and the network is loopback only. Only `generate-vet.sh` gets a writable build cache there (a volume at `$TMPDIR/gopamin-proctor/gocache`), so gopamin can't plant entries in it.
- **A script that reads a generated project** runs on the host and follows no symbolic link out of it: source `generate-common.sh` and use `no_link_path` for one file, `no_links` before a tool walks the folder, or report a link as a link, as `tree.sh` (`"symlink"`) and `edges-stat.sh` do; `tree.sh` also refuses a name with a newline, which would forge an entry in its one-name-per-line pass.

Three more checks run on every pull request:

- **Checks** (`.github/workflows/checks.yml`, also on every push to `main`) runs the CLI's gofmt, vet, `go test` and golangci-lint (the root `.golangci.yml`: a generated project's linters, `modernize` included, at the version `makefile.tmpl` pins as `GOLANGCI_LINT_VERSION`), then generates one project per type and API style (seven shapes between them using every broker and database family) and runs `make check` in each. It isn't a required check in the ruleset unless the owner adds it.

- **Workflow guard** (`.github/workflows/workflow-guard.yml`) fails a pull request that changes `.github/`, `scripts/`, `proctor/`, `.gitattributes`, `.gitmodules`, `.lfsconfig` or a `CODEOWNERS` file at the root or in `docs/` until the owner (`bezmoradi`; nobody else's labeling counts) adds the `review-override` label after its latest push; a later push needs the label added again. A `pull_request` run uses the pull request's own copy of those files, so such a change could make its own checks pass: the guard runs on `pull_request_target`, the base branch's copy, and only reads the pull request's files, labels, events and runs through the API, checking out and running nothing from it. So a change to the guard takes effect once it is on `main`.
- **Linked issue** (`.github/workflows/pull-requests.yml`) fails a pull request whose description doesn't close an issue (`Closes #12`); editing the description runs it again. Dependabot's pull requests pass: GitHub sets the author's login, so nobody else can claim `dependabot[bot]`.

## Conventions

- **No comments in Go code.** gopamin's own `.go` files and the Go templates carry no `//` or `/* */` comments, and neither does the Go code they generate; only directives (`//go:embed`, `//go:build`, `//nolint`) stay. Put the reasoning in this file, the generated AGENTS.md, or a commit message instead. Makefiles, YAML, Dockerfiles, compose, `.env` and shell scripts keep their comments. One exception: files that begin with `// Code generated ... DO NOT EDIT.` (the gRPC style's `user.pb.go` and `user.connect.go`) are a code generator's output, shipped exactly as `make generate` writes them; their comments are the generator's, and that header is what tells linters to skip them.
- **HTTP is the standard library only.** api and web-app run on `net/http` with no router framework; raise the trade-offs before adding one back, and before any major-version bump of a generated dependency.
- **Transport types live in the adapters.** API request/response and error types belong in `internal/adapters/api` (or a handler package), never in `internal/core`; domain entities carry no `json` tags.
- **Compose images are pinned to series tags** (`postgres:19`, `rabbitmq:4.4-management`, ...), never `:latest`. Kafka runs `apache/kafka` in KRaft mode, with no ZooKeeper.
- **Correctness beats compatibility.** Fix a mismodeled concept properly even when that changes the CLI or the generated code; generated projects are one-shot, so there is no upgrade path to protect.

## Version Management

Version is defined in `internal/commands/constants.go` (keep the `VERSION = "v…"` form: releases up to v1.2.0 read it from `main` for their update check, and the release workflow and `scripts/release.sh` read it too).

Releases come from `.github/workflows/release.yml`; `docs/development.md` ("Releasing") lists the owner's steps. Bump `VERSION` on `main`, then the owner pushes a tag `vX.Y.Z` on that commit. The workflow refuses a tag pushed by anyone else, not on `main`, or not equal to `VERSION`; runs `scripts/release.sh`, which builds `gopamin-<version>-<os>-<arch>.tar.gz` for linux and darwin on amd64 and arm64 (`CGO_ENABLED=0 go build -trimpath`; each holds `gopamin`, `LICENSE`, `NOTICES.txt` and a `SHA256SUMS` of them), the third-party notices, a `SHA256SUMS`, and `install.sh` rendered from `scripts/install.sh` by `scripts/release-install.sh` with the version and the archives' SHA-256 sums; checks them (the linux/amd64 `gopamin version` must print the tag); signs build provenance with `actions/attest`; and drafts the release. The owner publishes the draft. `scripts/install.sh` is POSIX `sh`, refuses to run unrendered, and needs curl, tar, sha256sum or shasum, git and Go (`gopamin new` runs Go): Go 1.27.5 or later, or Go 1.21 or later when `go env GOTOOLCHAIN` is `auto` or `<name>+auto`, so Go switches to the go1.27.5 that generated `go.mod` files require (it then prints a note, not a stop; `local`, `path`, `<name>+path` and a bare `<name>` can't download, so they need 1.27.5); it installs into `${GOPAMIN_INSTALL_DIR:-$HOME/.local/bin}`. It has no switch to download from anywhere but the release: to try it locally, edit the `base=` line in a copy of a rendered script.

`gopamin new` runs an **advisory, timed** update check (`internal/commands/version-checker.go`) against `https://api.github.com/repos/bezmoradi/gopamin/releases/latest`, which announces only a published release, the one `install.sh` installs (the Go module proxy would see a tag before its release is published). It sends `User-Agent: gopamin/<VERSION>`, reads at most 1 MiB, ignores a draft or prerelease, and prints a hint only when `tag_name` is `vMAJOR.MINOR.PATCH` and newer than `VERSION` (semver): the install command pointed at the running binary's folder, `go install …@<tag>`, and how to stop the check. It **never blocks** (3 s for the whole request), silently skips on any error, timeout or non-200, and is off when `GOPAMIN_NO_UPDATE_CHECK`, `CI` or `GITHUB_ACTIONS` is set. `version`/`help`/completion never run it.

Generated projects' `go` directive is pinned by the `generatedGoVersion` constant in `internal/scaffolder/scaffolder.go` (keep it in lockstep with this repo's `go.mod`). Their runtime modules are pinned in `internal/scaffolder/versions.go` (`modulePins`); bump them deliberately and re-run a generated cross-section (build, `make check`, govulncheck) before releasing.

`.github/rulesets/main.json` and `tags.json` are the rulesets applied on GitHub: on main, no deletion or force push, every change through a pull request merged by squash, and the `claude-review`, `Linked issue`, `Workflow guard` and `Proctor verdict` checks passing on a branch that is up to date with main, with no bypass; `v*` tags can be created, moved or deleted only by repository admins. Change them on GitHub and here together.
