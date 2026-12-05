# Flags

`gopamin new` creates a project in a new folder in the current directory:

```sh
gopamin new -n <name> -t <type> [-f <framework>] [-b <broker>] [-d <database>] -l <logger> [-c <ci>] [-o otel] [-a jwt] [-s swagger]
```

The type (`-t`) picks the project's main interface: HTML pages, JSON or GraphQL, or messages from a broker. A framework (`-f`), a broker (`-b`) and a database (`-d`) attach to it, and a CI pipeline (`-c`), observability (`-o`), authentication (`-a`) and API documentation (`-s`) can be added on top. Any framework works with any broker or none, any database or none, and any logger.

| Flag | What it sets | Required | Options |
|------|--------------|----------|---------|
| `-n`, `--name` | Project name, or a full module path | Always | Any string starting with a letter or digit; characters outside `A-Z a-z 0-9 . - _` are replaced with `-`. A module path such as `github.com/you/repo` sets the `go.mod` module as written; the folder name is lowercased. |
| `-t`, `--type` | The project's main interface | Always | `hello-world`, `web-app`, `api`, `worker` |
| `-f`, `--framework` | HTTP framework | Required for `api` and `web-app`; refused for `hello-world` and `worker` | `echo`, `chi`, `gin`, `httprouter`, `gorilla`, `http`, and `graphql` for `api` only |
| `-b`, `--broker` | Message broker: publishes a versioned event on every write and runs a consumer loop | Required for `worker`; optional for `api` and `web-app`; refused for `hello-world` | `kafka`, `rabbitmq`, `redis` |
| `-d`, `--database` | Database | Optional for every type | `mysql`, `mariadb`, `postgres`, `mongodb`, `cassandra`, `sqlite`, `dynamodb`, `badgerdb` |
| `-l`, `--logger` | Logging library | Always | `log`, `slog`, `logrus`, `zap` |
| `-c`, `--ci` | CI pipeline that builds, tests and runs `make lint` and `make arch-check` | Optional for every type | `github` (`.github/workflows/ci.yml`), `gitlab` (`.gitlab-ci.yml`) |
| `-o`, `--observability` | Observability | Optional for every type but `hello-world` | `otel`: OpenTelemetry traces and Go runtime metrics, exported over OTLP to a collector |
| `-a`, `--auth` | Authentication | Optional for `api` only | `jwt`: bearer-token middleware on every route and a demo `POST /login` that issues tokens (golang-jwt/v5, HS256 with the algorithm pinned) |
| `-s`, `--openapi` | API documentation | Optional for REST `api` only, not `graphql` | `swagger`: a templated `openapi.yaml` and Swagger UI at `/swagger` (swaggest/swgui) |

`gopamin new` refuses an invalid value or combination, or a name whose folder already exists, with a one-line message and exit status 1, and writes nothing.

## What the options produce

- A `worker` has no HTTP server, so it takes no `-f`; it runs on the messages its broker delivers.
- An `api` or `web-app` with `-b` is one binary that runs the HTTP server and a broker consumer side by side, and publishes an event on every write. An API that is also a worker is `-t api -f <framework> -b <broker>`.
- Kafka and RabbitMQ deliver events at least once: a message is committed or acknowledged only after it is processed, and a worker with a database stores each event once. Redis pub/sub delivers at most once.
- Redis is offered only as a broker (`-b redis`), not as a database.
- With a containerized database, a broker or `-o otel`, the project gets one `docker-compose.yml` that runs all of them, and `make docker-up` and `make docker-down` targets. SQLite and BadgerDB are embedded, so they need no container. The compose services publish their ports on `127.0.0.1` only, and the passwords in `.env` are generated per project.
- Every `api`, `web-app` and `worker` ships a `Dockerfile` that builds a non-root distroless image; the project's `AGENTS.md` explains running it next to the compose services.
- Every project ships a `.go-arch-lint.yml` and `make arch` and `make arch-check` targets, which fail when a package breaks the Clean Architecture dependency rule.
- The options add up: one `api` can have a framework, a broker, a database, a logger, CI, observability, authentication and OpenAPI docs at once.
