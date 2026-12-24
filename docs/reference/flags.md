# Flags

`gopamin new` creates a project in a new folder in the current directory, or in the folder `--dir` names:

```sh
gopamin new -n <name> -t <type> [-p <api-style>] [-b <broker>] [-d <database>] [-c <ci>] [-o otel] [-a jwt] [-s swagger] [--audit] [--dir <folder>]
```

The type (`-t`) picks the project's main interface: HTML pages, JSON, GraphQL, gRPC, tools for coding agents (MCP), or messages from a broker. Every HTTP project runs on Go's standard `net/http`; an `api` picks REST, GraphQL, gRPC or MCP with `-p`. A broker (`-b`) and a database (`-d`) attach to it, and a CI pipeline (`-c`), observability (`-o`), authentication (`-a`) and API documentation (`-s`) can be added on top. Every API style works with any broker or none, and any database or none. Every project but a `hello-world` logs through `log/slog` behind a logger port.

| Flag | What it sets | Required | Options |
| --- | --- | --- | --- |
| `-n`, `--name` | Project name, or a full module path | Always | A string that starts with a letter or digit and is a module path Go accepts ([Names](#names)); characters outside `A-Z a-z 0-9 . - _` are replaced with `-`. A module path such as `github.com/you/repo` sets the `go.mod` module as written. The project's folder and its entry point, `cmd/<name>/main.go`, are both named after the path's last element in lower case (the one before it for a `/v2`-style suffix), so `-n github.com/you/repo` creates `repo/` and `go build` and `go install` name the binary `repo`; [Names](#names) lists the names it changes. |
| `-t`, `--type` | The project's main interface | Always | `hello-world`, `web-app`, `api`, `worker` |
| `-p`, `--api-style` | The API's style | Optional for `api` only (default `rest`) | `rest`: a JSON REST API, handlers in `internal/adapters/handlers/rest`; `graphql`: a GraphQL API (graph-gophers/graphql-go, schema-first), handlers in `internal/adapters/handlers/graphql`; `grpc`: a gRPC API served by ConnectRPC (`connectrpc.com/connect/v2`) that also speaks gRPC-Web and Connect's HTTP+JSON on the same port, schema in `proto/user/v1/user.proto`, generated code in `internal/adapters/proto`, handlers in `internal/adapters/handlers/grpc`; `mcp`: a [Model Context Protocol](https://modelcontextprotocol.io) server on the official Go SDK, over HTTP at `/mcp` or over stdio, tools in `internal/adapters/handlers/mcp` |
| `-b`, `--broker` | Message broker: publishes a versioned event on every write and runs a consumer loop | Required for `worker`; optional for `api` and `web-app`; refused for `hello-world` | `kafka`, `rabbitmq`, `redis` |
| `-d`, `--database` | Database: one URL key in `.env` (`POSTGRES_URL`, `MYSQL_URL`, ...) that the app checks at startup | Optional for every type but `hello-world` | `mysql`, `postgres`, `mongodb`, `cassandra`, `sqlite`, `dynamodb` |
| `-c`, `--ci` | CI pipeline that builds and runs `make check` | Optional for every type | `github` (`.github/workflows/ci.yml`, and `.github/dependabot.yml` for weekly updates of the actions and Go modules), `gitlab` (`.gitlab-ci.yml`) |
| `-o`, `--observability` | Observability | Optional for every type but `hello-world` | `otel`: OpenTelemetry traces (requests, database calls, publishing and consuming) and Go runtime metrics, exported over OTLP to a collector |
| `-a`, `--auth` | Authentication | Optional for `api` only | `jwt`: bearer-token middleware on every route (a Connect interceptor for `grpc`) and a demo `POST /login` that issues tokens (golang-jwt/v5, HS256 with the algorithm pinned). Each user record belongs to the user who created it, and nobody else can read or change it |
| `-s`, `--openapi` | API documentation | Optional for REST `api` only, not `graphql`, `grpc` or `mcp` | `swagger`: a templated `openapi.yaml` and Swagger UI at `/swagger` (swaggest/swgui) |
| `--audit` | Audit log: one `audit_log` row (time, actor, action, record id) per create, rename and delete, in the same transaction as the change | Optional; needs `-a jwt` and `-d mysql`, `postgres` or `sqlite` | On when present |
| `--dir` | The folder to generate into, in place of the one named after `-n` | Optional for every type | A folder that doesn't exist yet (its parent must), or an existing one that is empty apart from `.git`, such as `.` for an empty clone of your repository. With a `.git` already there, gopamin keeps it and skips `git init`. A symbolic link, also one written with a trailing slash (`link/`), or a file is refused; a link in a parent folder is followed. If generation fails, gopamin deletes what it wrote, but never the existing folder or its `.git`. |

`gopamin new` refuses an invalid value or combination, a name whose folder already exists, or a `--dir` folder that holds anything but `.git`, with a one-line message and exit status 1, and writes nothing.

## Names

A name can start with a letter or digit and still be refused, always with exit status 1:

- A path element `vendor`, in lower case, such as `github.com/you/vendor`: Go reserves it for vendored packages and wouldn't compile the project. gopamin refuses it for every type and writes nothing.
- A module path `go mod init` refuses, such as `a//b`, `my-app/`, `a.` (an element ending in a dot), `con` or `aux.txt` (names Windows reserves), `go`, or `example.com/x/v1`. gopamin runs `go mod init` before it writes any project file, prints Go's reason, and removes the folder if it created it.
- A module path the chosen options can't be built under, such as that of a module the project requires (`github.com/google/uuid` for an `api`) or `std`. This shows only when Go fetches the modules, after the files are written; gopamin prints Go's reason and deletes what it wrote.

The folder and the entry point take the last element in lower case, with these changes; the module path keeps the name as written:

| Last element | Folder |
| --- | --- |
| Starts with `.`, `-` or `_` | Without them: `github.com/you/_repo` gives `repo/` |
| Ends in `.go` | Without it: `x.go` gives `x/` |
| `testdata`, or `vendor` with a capital (`Vendor`), folders Go's tools skip | With `-app`: `testdata-app/` |
| A name at the top of a generated project: `cmd`, `configs`, `internal`, `migrations`, `proto`, or a file such as `Makefile` or `LICENSE` | With `-app`: `internal-app/`. The binary is built at the project's top and `.gitignore` lists it, so it can't share a name with a folder or file there |
| A major version such as `v2` | The element before it: `github.com/you/repo/v2` gives `repo/`; `v2` alone gives `app/` |

## What the options produce

- A `web-app`'s handlers are in `internal/adapters/handlers/web`.
- A `grpc` API ships the generated `.pb.go` and `.connect.go` files, so it builds offline, plus `make generate`, which runs pinned `buf`, `protoc-gen-go` and `protoc-gen-connect-go` after the `.proto` changes. It serves the standard gRPC health service beside `/healthz` and `/readyz`, and server reflection when `GRPC_REFLECTION=true`.
- An `mcp` API has five tools for the example user: list, get, create, rename and delete. `MCP_TRANSPORT` in `.env` picks `http` (the default) or `stdio`; over stdio, logs go to stderr. With `-a jwt`, HTTP calls need the bearer token, and stdio calls act as the user in `MCP_STDIO_USER`.
- A `worker` has no HTTP server; it runs on the messages its broker delivers.
- An `api` or `web-app` with `-b` is one binary that runs the HTTP server and a broker consumer side by side, and publishes an event on every write. An API that is also a worker is `-t api -b <broker>`.
- With `-d mysql`, `postgres` or `sqlite`, an `api` or `web-app` with `-b` writes each event to an `outbox` table in the same transaction as the change and publishes it from there, so a crash or a broker outage delays an event but never loses it, and every attempt carries the same event id. With another database, or none, the event is published after the write, so a crash between the two loses it; the project's `AGENTS.md` says so.
- With the same three databases, a create accepts an idempotency key (the `Idempotency-Key` header, gRPC metadata, a GraphQL or MCP argument, a hidden field in the web form): a retry with the same key within 24 hours returns the first result instead of adding a second user. The other databases have no such keys.
- With `-a jwt`, `POST /login` knows two demo users, `admin` and `demo`, whose passwords `gopamin new` prints once. A `web-app` has no authentication, so its users belong to nobody.
- Every broker delivers events at least once: a message is committed or acknowledged only after it is processed, and a worker with a database stores each event once. A message that can never be processed goes to a dead-letter topic, queue or stream; other failures are retried until they succeed. Each service reads through its own consumer group (Kafka, Redis Streams) or its own queue bound to a fanout exchange (RabbitMQ), so every service gets every event.
- Kafka, RabbitMQ, Redis and Cassandra each have a TLS switch in `.env` (`KAFKA_TLS`, ...), off for the local containers.
- A `web-app`'s pages have forms to add, rename and delete users (post, then redirect).
- Every `api`, `web-app` and `worker` gets a `.env` with its generated secrets, ignored by Git, and a committed `.env.example` with the same keys and placeholder values.
- Redis is offered only as a broker (`-b redis`), not as a database.
- With a containerized database, a broker or `-o otel`, the project gets one `docker-compose.yml` that runs all of them, and `make dev`, which starts them, applies the migrations and runs the app, besides `make docker-up` and `make docker-down`. Each port is set once, in `.env`. SQLite is embedded, so it needs no container. The compose services publish their ports on `127.0.0.1` only, and the passwords in `.env` are generated per project.
- Every `api`, `web-app` and `worker` ships a `Dockerfile` that builds a non-root distroless image; the project's `AGENTS.md` explains running it next to the compose services.
- Every `api`, `web-app` and `worker` reads `.env` through `configs.Load()` at startup, which reports every missing or malformed key in one error before anything connects, and refuses the public `JWT_SECRET` of `.env.example`; adapters get their settings from it and never read the environment themselves.
- Every project has a `.gopamin.json` with the Gopamin version and the flags that made it.
- Every project ships a `.go-arch-lint.yml`, a `make arch-check` target that fails when a package breaks the Clean Architecture dependency rule, and `make check`, which runs gofmt, vet, lint and `arch-check`. A `hello-world` is one `main.go`, so its config has only the `cmd` component.
- The options add up: one `api` can have an API style, a broker, a database, CI, observability, authentication and OpenAPI docs at once.
