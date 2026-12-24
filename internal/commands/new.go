package commands

import (
	"fmt"
	"os"

	"github.com/bezmoradi/gopamin/internal/scaffolder"
	"github.com/spf13/cobra"
)

var (
	database      string
	apiStyle      string
	broker        string
	name          string
	dir           string
	projectType   string
	ci            string
	observability string
	auth          string
	openapi       string
	audit         bool
)

var newCmd = &cobra.Command{
	Example: `To create a simple hello world app, run the following command:
 gopamin new -n HelloWorld -t hello-world
To generate into the current folder, such as an empty clone of your repository, run the following command:
 gopamin new -n github.com/you/repo -t api --dir .
To create a web application with MySQL support, run the following command:
 gopamin new -n HelloWorld -t web-app -d mysql
To create a REST API, run the following command:
 gopamin new -n HelloWorld -t api
To create a GraphQL API with MongoDB integration, run the following command:
 gopamin new -n HelloWorld -t api -p graphql -d mongodb
To create a gRPC API with PostgreSQL integration, run the following command:
 gopamin new -n HelloWorld -t api -p grpc -d postgres
To create an MCP server for coding agents with SQLite and authentication, run the following command:
 gopamin new -n HelloWorld -t api -p mcp -d sqlite -a jwt
To create a worker (a broker-driven service with no HTTP server) using the Kafka message broker, run the following command:
 gopamin new -n HelloWorld -t worker -b kafka`,
	Use:   "new",
	Short: "Create a new project",
	PreRun: func(cmd *cobra.Command, args []string) {
		if latest := newerVersion(); latest != "" {
			fmt.Print(updateHint(latest))
		}
	},
	Run: func(cmd *cobra.Command, args []string) {
		if !argsValidator() {
			os.Exit(1)
		}
		scaffolder.New(name, dir, scaffolder.Project{
			ProjectType:   projectType,
			APIStyle:      apiStyle,
			Broker:        broker,
			Database:      database,
			CI:            ci,
			Observability: observability,
			Auth:          auth,
			OpenAPI:       openapi,
			Audit:         audit,
			Generator:     VERSION,
		})
	},
}

func init() {
	newCmd.Flags().StringVarP(&name, "name", "n", "", `Name of the project, or a full module path such as github.com/you/repo.
Characters outside A-Z a-z 0-9 . - _ become "-", so "my demo app" (quoted) becomes "my-demo-app".
It must be a module path "go mod init" accepts, with no element named "vendor".
The project goes in a new folder named after the path's last element, lower-cased (github.com/you/repo gives "repo"); see --dir.
The folder drops a leading ".", "-" or "_" and a ".go" ending, and adds "-app" to a name that Go's tools skip or
the project uses itself, such as "testdata", "cmd" or "internal" (github.com/you/internal gives "internal-app").`)

	newCmd.Flags().StringVar(&dir, "dir", "", `Folder to generate the project in, instead of the one named after -n. Either a folder that
doesn't exist yet, or one that is empty apart from .git, such as "." for the current folder.
With a .git already there, gopamin skips "git init"; if generation fails, it deletes what it
wrote but leaves the folder and its .git.`)

	newCmd.Flags().StringVarP(&projectType, "type", "t", "", `Type of the project. Available types are:
 - hello-world (A plain main.go that logs one line with log/slog; takes no -p, -b or -d).
 - web-app (A server-rendered HTML app on Go's net/http. "-d" is optional).
 - api (An API on Go's net/http: REST, GraphQL, gRPC or MCP; see "-p". "-d" is optional).
 - worker (A broker-driven service with no HTTP server. Requires the "-b" flag).`)

	newCmd.Flags().StringVarP(&apiStyle, "api-style", "p", "", `The style of an "api" project. Optional (default "rest"); not allowed for other types. Available values are:
 - rest (a JSON REST API; handlers in internal/adapters/handlers/rest)
 - graphql (a GraphQL API; handlers in internal/adapters/handlers/graphql)
 - grpc (a gRPC API served by ConnectRPC: gRPC, gRPC-Web and Connect JSON on one port;
   schema in proto/, handlers in internal/adapters/handlers/grpc)
 - mcp (a Model Context Protocol server: tools for coding agents over streamable HTTP or
   stdio; handlers in internal/adapters/handlers/mcp)`)

	newCmd.Flags().StringVarP(&broker, "broker", "b", "", `The message broker. Required for the "worker" type; optional for "api"/"web-app" (adds a producer on writes + a consumer loop alongside the HTTP server). Available values are:
 - kafka
 - rabbitmq
 - redis`)

	newCmd.Flags().StringVarP(&database, "database", "d", "", `Type of the database. Optional for api, web-app and worker; not allowed for hello-world. Available values are:
 - mysql
 - cassandra
 - postgres
 - mongodb
 - sqlite
 - dynamodb`)

	newCmd.Flags().StringVarP(&ci, "ci", "c", "", `Optional CI pipeline to generate. Available values are:
 - github (.github/workflows/ci.yml, and .github/dependabot.yml for weekly updates)
 - gitlab (.gitlab-ci.yml)
The pipeline runs "go build ./..." and "make check".`)

	newCmd.Flags().StringVarP(&observability, "observability", "o", "", `Optional observability stack to generate (for "api", "web-app", and "worker"). Available values are:
 - otel (OpenTelemetry: traces + Go runtime metrics, OTLP export to a collector; HTTP
   request spans for api/web-app, RPC spans for a grpc api, database and message spans)
It adds an "internal/adapters/observability" package, an OTEL_* block in .env, and a
collector service in docker-compose.yml. Configure it via the standard OTEL_* env vars.`)

	newCmd.Flags().StringVarP(&auth, "auth", "a", "", `Optional authentication to generate (for "api" projects only). Available values are:
 - jwt (bearer-token JWT: a validation middleware protecting every app route (a Connect
   interceptor for a grpc api), plus a demo POST /login token issuer, using golang-jwt/v5 with HS256 + algorithm pinning;
   each user reads and changes only the data it created)
It adds an "internal/adapters/handlers/auth" package and a JWT_*/AUTH_* block in .env.`)

	newCmd.Flags().StringVarP(&openapi, "openapi", "s", "", `Optional API documentation to generate (for REST "api" projects only). Available values are:
 - swagger (a templated openapi.yaml describing the generated API, plus embedded
   Swagger UI served at /swagger with the spec at /openapi.yaml, via swaggest/swgui)
It adds "openapi.yaml" + an OpenAPI serving handler to "internal/adapters/api".`)

	newCmd.Flags().BoolVar(&audit, "audit", false, `Record who changed what in an append-only audit_log table, written in the same transaction
as the change. Only for "api" projects with "-a jwt" and a SQL database (-d mysql, postgres or sqlite).`)

	rootCmd.AddCommand(newCmd)
}
