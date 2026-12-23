<h1 align="center">⚙️ Engineered, Not Vibe Coded</h1>

<p align="center">
  <img src="https://img.shields.io/badge/Engineered-not%20vibe%20coded-blue?style=for-the-badge" alt="Engineered, not vibe coded">
</p>

## #1 STOP VIBE CODING <img src="https://img.shields.io/badge/Merged-8957e5?style=flat-square&logo=git&logoColor=white" alt="Merged">

```diff
- vibe coded: shipped because it compiled
+ engineered: designed, reviewed, documented
```

<sub>✅ Approved by human reviewers · All checks passed</sub>

# Gopamin

Gopamin is a CLI that creates Go projects: a hello-world app, a server-rendered web app, a REST, GraphQL, gRPC or MCP API, or a worker driven by a message broker, on Go's standard `net/http`, with the broker and database you choose.

Every project follows the [Standard Go Project Layout](https://github.com/golang-standards/project-layout), a set of layout patterns common in the Go community (not an official standard from the Go team), and [The Clean Architecture](https://blog.cleancoder.com/uncle-bob/2012/08/13/the-clean-architecture.html), also known as Ports and Adapters or Hexagonal Architecture: the business logic in `internal/core` imports no framework, driver or other third-party package, and the adapters around it do the input and output.

- The type (`-t`) picks the project's main interface, an API style (`-p`) picks REST, GraphQL, gRPC or MCP for an API, and a broker (`-b`) and a database (`-d`) attach to it. A CI pipeline (`-c`), OpenTelemetry (`-o`), JWT authentication (`-a`) and Swagger docs (`-s`) can be added on top. [Flags](docs/reference/flags.md) lists every option and which types take it.
- Databases: PostgreSQL, MySQL, SQLite, MongoDB, Cassandra or DynamoDB. Brokers: Kafka, RabbitMQ or Redis Streams.
- An API or web app with a broker is one binary that runs the HTTP server and a broker consumer side by side, and publishes an event on every write. Every broker delivers each event at least once to every service; a consumer retries temporary failures and moves a message that can never succeed to a dead-letter topic, queue or stream.
- Every project but hello-world checks its `.env` at startup and reports every missing or malformed setting at once.
- Every project ships a `.go-arch-lint.yml`, and `make arch-check` fails the build when a package breaks the Clean Architecture dependency rule.
- Every project but hello-world ships a `Dockerfile`, and a project with a containerized database, a broker or OpenTelemetry gets one `docker-compose.yml` that runs them all.
- Each project's own `README.md` and `AGENTS.md` explain how to run, check and change it.

## Install

On Linux or macOS, amd64 or arm64:

```sh
curl -fsSL https://github.com/bezmoradi/gopamin/releases/latest/download/install.sh | sh
```

Gopamin runs Go to create projects (`go mod init`, `go get` and `go mod tidy`), so it needs Git and Go 1.27.5 or later. Go 1.21 or later also works if Go may download toolchains, which it does by default. The script checks for these and stops with a one-line message if anything is missing. It also checks the archive's SHA-256 sum and installs `gopamin` into `~/.local/bin`, without sudo. [Installation](docs/guides/install.md) covers installing into another folder, updating, checking the script before it runs, and the other tools a project uses.

## Quick start

Create a REST API with PostgreSQL, then run it:

```sh
gopamin new -n my-api -t api -d postgres
cd my-api
make dev          # start PostgreSQL in Docker, create the tables and run the app
```

`-n` also takes a module path: `-n github.com/you/my-api` creates `my-api/`. To generate into a folder you already have, such as an empty clone of your repository, add `--dir .` there.

More combinations:

| Command | What it creates |
|---------|-----------------|
| `gopamin new -n app -t hello-world` | A plain `main.go` that logs one line |
| `gopamin new -n app -t api` | A REST API with an in-memory store |
| `gopamin new -n app -t api -b kafka -d postgres` | A REST API that stores each write in PostgreSQL and publishes and consumes events through Kafka |
| `gopamin new -n app -t api -p graphql -d mysql` | A GraphQL API with MySQL |
| `gopamin new -n app -t api -p grpc -d postgres` | A gRPC API with PostgreSQL, served by ConnectRPC (gRPC, gRPC-Web and Connect JSON on one port) |
| `gopamin new -n app -t api -p mcp -d sqlite` | An MCP server for coding agents with SQLite, over HTTP or stdio |
| `gopamin new -n app -t web-app -d mongodb` | A server-rendered web app with MongoDB |
| `gopamin new -n app -t worker -b rabbitmq -d postgres` | A worker that consumes `user.created` events from RabbitMQ and stores each one once |
| `gopamin new -n app -t api -d postgres -a jwt -s swagger` | A REST API with PostgreSQL, JWT authentication, and Swagger UI at `/swagger` |
| `gopamin new -n app -t api -d postgres -a jwt --audit` | A REST API whose every change also writes an audit row naming who made it |
| `gopamin new -n app -t api -d mysql -o otel -c github` | A REST API with MySQL, OpenTelemetry traces and metrics, and a GitHub Actions pipeline |
| `gopamin new -n app -t api -b kafka -d postgres -o otel -a jwt -s swagger -c gitlab` | Every option at once |

`gopamin new -h` prints every flag.

## Documentation

[docs/README.md](docs/README.md) lists every page:

- [Installation](docs/guides/install.md): install, install somewhere else, update, check the script first, and what else a project needs.
- [Flags](docs/reference/flags.md): every flag of `gopamin new`, its options, and the rules between them.
- [Development](docs/development.md): build Gopamin from source, check a change, and release it.

## Contributing

We accept issues, not pull requests. Report a bug or suggest an idea or an improvement in an issue, and we analyze it and make the change ourselves: [CONTRIBUTING.md](CONTRIBUTING.md) says how.

## Author

This project is maintained by [Bez Moradi](https://github.com/bezmoradi).

## License

Gopamin is licensed under [MIT](LICENSE).
