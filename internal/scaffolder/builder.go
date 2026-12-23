package scaffolder

import "github.com/bezmoradi/gopamin/internal/project"

const buildSuccessMessage = "project has been successfully created. Please consult the README.md file for instructions and guidance."

type Project = project.Project

type generator struct {
	p       *Project
	err     error
	modules []string
	env     []string
	readme  []string
}

func (g *generator) file(keys ...string) {
	if g.err == nil {
		g.err = fileGenerator(keys, g.p)
	}
}

func (g *generator) envFile(keys ...string) {
	g.file(keys...)
	if g.err != nil {
		return
	}
	example := *g.p
	example.Secrets = project.Secrets{
		JWTSecret:            "change-me-to-at-least-32-random-bytes",
		AdminPasswordHash:    "change-me-run-make-hash-password",
		DemoPasswordHash:     "change-me-run-make-hash-password",
		DatabasePassword:     "change-me",
		DatabaseRootPassword: "change-me",
		BrokerPassword:       "change-me",
	}
	g.err = renderFile(keys, &example, ".env.example", "# Copy this file to .env and replace every change-me value.\n\n")
}

func (g *generator) need(modules ...string) {
	g.modules = append(g.modules, modules...)
}

var buildersMap = map[string]func(g *generator){
	"api":         buildAPI,
	"web-app":     buildWebApp,
	"worker":      buildWorker,
	"hello-world": buildHelloWorld,
}

var ciRecipes = map[string]string{
	"github": "github-ci",
	"gitlab": "gitlab-ci",
}

var coreRepositoryFiles = []string{
	"user",
	"user-repository-interface",
	"user-service-interface",
	"user-service",
}

type databaseRecipe struct {
	repository string
	packages   []string
}

func buildCommon(g *generator) {
	p := g.p
	g.file("gitignore")
	g.file("license")
	g.file("agents")
	g.file("manifest")
	if p.CI != "" {
		g.file(ciRecipes[p.CI])
	}

	hello := p.ProjectType == "hello-world"
	if !hello {
		g.file("logger-interface")
		g.file("slog-logger")
	}

	if p.Broker != "" {
		g.file(p.Broker + "-microservice-broker")
		g.file("events")
		g.need(workerRecipes[p.Broker]...)
		g.need("github.com/google/uuid")
	}
	if p.Broker != "" || p.Audit {
		g.file("user-events")
	}
	if p.TracesDatabase() {
		g.file("traced-repository")
	}
	if p.HasObservability() {
		g.file("observability")
		g.file("otel-collector")
		g.need(observabilityPackages...)
		g.need("github.com/google/uuid")
		if p.IsGRPC() {
			g.need("connectrpc.com/otelconnect")
		}
	}
	if p.HasAuth() {
		g.file("auth")
		g.file("hash-password-cmd")
		g.need("github.com/golang-jwt/jwt/v5")
	}
	if p.HasOpenAPI() {
		g.file("openapi-spec")
		g.file("openapi-serve")
		g.need("github.com/swaggest/swgui")
	}

	env := []string{"env"}
	if hello {
		env = nil
	}
	env = append(env, g.env...)
	if p.Database != "" {
		env = append(env, p.Database+"-env")
	}
	if p.Broker != "" {
		env = append(env, p.Broker+"-microservice-env")
	}
	if p.HasObservability() {
		env = append(env, "otel-env")
	}
	if p.HasAuth() {
		env = append(env, "auth-env")
	}
	if len(env) > 0 {
		g.envFile(env...)
	}

	readme := []string{"readme"}
	if p.Database != "" {
		readme = append(readme, p.Database+"-readme")
	}
	g.file(append(readme, g.readme...)...)

	makefile := []string{"makefile"}
	if p.HasCompose() {
		makefile = append(makefile, "docker-makefile")
		g.file("docker-compose")
	}
	if p.IsRelational() {
		makefile = append(makefile, "migrate-makefile")
	}
	g.file(makefile...)

	if !hello {
		g.file("configs")
		g.need("github.com/joho/godotenv")
	}
	g.file("arch-lint")
	g.file("golangci")
	if !hello {
		g.file("dockerfile")
		g.file("dockerignore")
	}
}

var observabilityPackages = []string{
	"go.opentelemetry.io/otel",
	"go.opentelemetry.io/otel/sdk",
	"go.opentelemetry.io/otel/sdk/metric",
	"go.opentelemetry.io/otel/exporters/otlp/otlptrace/otlptracegrpc",
	"go.opentelemetry.io/otel/exporters/otlp/otlpmetric/otlpmetricgrpc",
	"go.opentelemetry.io/contrib/instrumentation/net/http/otelhttp",
	"go.opentelemetry.io/contrib/instrumentation/runtime",
}

func buildDatabase(g *generator, database string) {
	for _, key := range coreRepositoryFiles {
		if key == "user-service" && g.p.PublishesDirectly() {
			g.file("event-publisher-interface")
		}
		g.file(key)
	}

	recipe := databaseRecipes[database]
	if recipe.repository != "" {
		g.file(recipe.repository)
	}

	if g.p.IsRelational() {
		g.file("migration-up")
		g.file("migration-down")
	}
	if g.p.Transactional() {
		g.file("migration-idempotency-up")
		g.file("migration-idempotency-down")
	}
	if g.p.UsesOutbox() {
		g.file("migration-outbox-up")
		g.file("migration-outbox-down")
	}
	if g.p.Audit {
		g.file("migration-audit-up")
		g.file("migration-audit-down")
	}
	if database == "sqlite" {
		g.file("migrations-embed")
	}

	g.need(recipe.packages...)
}
