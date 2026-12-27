# Working on Gopamin

Instructions for every coding agent and contributor, whatever tool they use. This page holds what applies everywhere; read the page for a folder before you change something in it.

| Before you change | Read |
| --- | --- |
| the CLI, the scaffolder, a template or a pinned module | [internal/AGENTS.md](internal/AGENTS.md) |
| a specification, or a script in `proctor/env/` | [proctor/AGENTS.md](proctor/AGENTS.md) |
| a workflow, a required check or a ruleset | [.github/AGENTS.md](.github/AGENTS.md) |
| the version, or a release or install script | [scripts/AGENTS.md](scripts/AGENTS.md) |
| how checks, reviews and releases are run | [docs/development.md](docs/development.md) |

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
scripts/release.sh 1.8.0 /tmp/gopamin-dist

# Run commands
gopamin version
gopamin new -h
gopamin new -n my-app -t api -d mysql
gopamin new -n my-app -t api -p graphql -d mysql
# an MCP server, and an audit log of who changed what:
gopamin new -n my-app -t api -p mcp -d sqlite -a jwt --audit
# an API that also produces/consumes events and owns a database:
gopamin new -n my-app -t api -b kafka -d postgres
# a broker-driven worker that persists what it consumes:
gopamin new -n my-worker -t worker -b kafka -d postgres
```

## Package Structure

- `main.go` - Entry point, invokes root command
- `internal/commands/` - Cobra CLI commands and validation
- `internal/project/` - The `Project` type every template renders with, plus the derived predicates (`PublishesEvents`, `Transactional`, `UsesOutbox`, `PublishesDirectly`, `TracesDatabase`, `HasCompose`, `IsRelational`, `HasHTTP`, ...) that both the scaffolder and the templates branch on
- `internal/scaffolder/` - Project scaffolding logic (data-driven recipes + one build function per project type)
- `internal/templates/` - Embedded template files (using Go's `embed`)
- `internal/nocomments/` - The comment check, a program of its own that isn't part of the `gopamin` binary
- `scripts/` - Release tooling: `release.sh` (archives + checksums), `release-install.sh` (renders `install.sh`), `install.sh` (the one-command installer template); see [scripts/AGENTS.md](scripts/AGENTS.md)

## Testing

There are no unit tests, in gopamin or in the projects it generates: don't add a `*_test.go`, a `*_test.tmpl`, a `make test` target or a CI test step. What Proctor can check has a scenario in `proctor/specs/`; check the rest by generating real projects and running them.

## Conventions

- **No comments, in any language.** That covers gopamin's own code, scripts, workflows and specifications, the templates, and every file they generate but Markdown; lint and type suppressions are comments too. The only lines that stay are `//go:build`, `//go:embed`, a script's `#!` line, `// indirect` in `go.mod`, and the generator output in `verbatim` (the gRPC style's `user.pb.go` and `user.connect.go`, shipped exactly as `make generate` writes them). Put the reasoning in a name, in the `AGENTS.md` it belongs to, in the generated README or AGENTS.md, or in a commit message. `go run ./internal/nocomments` enforces it, from the Git hook and in CI; [docs/development.md](docs/development.md#comments) says how it reads each file.
- **HTTP is the standard library only.** api and web-app run on `net/http` with no router framework; raise the trade-offs before adding one back, and before any major-version bump of a generated dependency.
- **Transport types live in the adapters.** API request/response and error types belong in `internal/adapters/api` (or a handler package), never in `internal/core`; domain entities carry no `json` tags.
- **Compose images are pinned to series tags** (`postgres:19`, `rabbitmq:4.4-management`, ...), never `:latest`. A healthcheck proves that clients can connect, not that the process is up: Cassandra runs a CQL query because `nodetool status` reports UN before port 9042 accepts clients; DynamoDB Local answers a real ListTables call; RabbitMQ opens a connection to the AMQP port, never `rabbitmq-diagnostics`, which, run before the broker has written its Erlang cookie, writes one the broker can't read, so the broker exits. DynamoDB Local runs as root because Docker creates its data volume owned by root. Kafka runs `apache/kafka` in KRaft mode, with no ZooKeeper.
- **Correctness beats compatibility.** Fix a mismodeled concept properly even when that changes the CLI or the generated code; generated projects are one-shot, so there is no upgrade path to protect.

## Git worktrees

A second checkout goes in `.worktrees/<name>`, which Git ignores, never in a folder outside the repository or one named after a tool. Remove it once its work is merged:

```sh
git worktree add .worktrees/<name> -b <branch>
git worktree remove .worktrees/<name>
```
