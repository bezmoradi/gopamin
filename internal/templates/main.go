package templates

import (
	"embed"
	"fmt"
)

//go:embed api/files common/files database/files hello-world/files microservice/files web-app/files
var files embed.FS

type entry struct {
	src string
	out string
}

var registry = map[string]entry{
	"env":                        {"common/files/env.tmpl", ".env"},
	"readme":                     {"common/files/readme/readme.tmpl", "README.md"},
	"makefile":                   {"common/files/makefile.tmpl", "Makefile"},
	"docker-compose":             {"common/files/docker-compose.tmpl", "docker-compose.yml"},
	"docker-makefile":            {"common/files/docker-makefile.tmpl", "Makefile"},
	"migrate-makefile":           {"common/files/migrate-makefile.tmpl", "Makefile"},
	"migration-up":               {"common/files/migration-up.tmpl", "migrations/000001_create_users.up.sql"},
	"migration-down":             {"common/files/migration-down.tmpl", "migrations/000001_create_users.down.sql"},
	"migration-idempotency-up":   {"database/files/migrations/idempotency-up.tmpl", "migrations/000002_create_idempotency_keys.up.sql"},
	"migration-idempotency-down": {"database/files/migrations/idempotency-down.tmpl", "migrations/000002_create_idempotency_keys.down.sql"},
	"migration-outbox-up":        {"database/files/migrations/outbox-up.tmpl", "migrations/000003_create_outbox.up.sql"},
	"migration-outbox-down":      {"database/files/migrations/outbox-down.tmpl", "migrations/000003_create_outbox.down.sql"},
	"migration-audit-up":         {"database/files/migrations/audit-up.tmpl", "migrations/000004_create_audit_log.up.sql"},
	"migration-audit-down":       {"database/files/migrations/audit-down.tmpl", "migrations/000004_create_audit_log.down.sql"},
	"traced-repository":          {"common/files/internal/adapters/observability/repository.tmpl", "internal/adapters/observability/repository.go"},
	"manifest":                   {"common/files/manifest.tmpl", ".gopamin.json"},
	"mcp-handler":                {"api/files/internal/adapters/handlers/mcp/tools.tmpl", "internal/adapters/handlers/mcp/tools.go"},
	"mcp-readme":                 {"api/files/readme/mcp-readme.tmpl", "README.md"},
	"migrations-embed":           {"database/files/migrations/embed.tmpl", "migrations/migrations.go"},
	"observability":              {"common/files/internal/adapters/observability/otel.tmpl", "internal/adapters/observability/otel.go"},
	"otel-collector":             {"common/files/otel-collector.tmpl", "configs/otel-collector.yaml"},
	"otel-env":                   {"common/files/otel-env.tmpl", ".env"},
	"auth":                       {"common/files/internal/adapters/handlers/auth/auth.tmpl", "internal/adapters/handlers/auth/auth.go"},
	"auth-env":                   {"common/files/auth-env.tmpl", ".env"},
	"dockerfile":                 {"common/files/dockerfile.tmpl", "Dockerfile"},
	"dockerignore":               {"common/files/dockerignore.tmpl", ".dockerignore"},
	"gitignore":                  {"common/files/gitignore.tmpl", ".gitignore"},
	"license":                    {"common/files/license.tmpl", "LICENSE"},
	"agents":                     {"common/files/AGENTS.tmpl", "AGENTS.md"},
	"arch-lint":                  {"common/files/arch-lint.tmpl", ".go-arch-lint.yml"},
	"golangci":                   {"common/files/golangci.tmpl", ".golangci.yml"},
	"github-ci":                  {"common/files/github-ci.tmpl", ".github/workflows/ci.yml"},
	"dependabot":                 {"common/files/dependabot.tmpl", ".github/dependabot.yml"},
	"gitlab-ci":                  {"common/files/gitlab-ci.tmpl", ".gitlab-ci.yml"},
	"health-handler":             {"common/files/internal/adapters/handlers/health/health.tmpl", "internal/adapters/handlers/health/health.go"},
	"middleware":                 {"common/files/internal/adapters/handlers/middleware/middleware.tmpl", "internal/adapters/handlers/middleware/middleware.go"},
	"memory-repository":          {"common/files/internal/adapters/repositories/memory/repository.tmpl", "internal/adapters/repositories/memory/repository.go"},
	"user":                       {"common/files/internal/core/user/domain/user.tmpl", "internal/core/user/domain/user.go"},
	"user-repository-interface":  {"common/files/internal/core/user/ports/user-repository.interface.tmpl", "internal/core/user/ports/user-repository.interface.go"},
	"user-service-interface":     {"common/files/internal/core/user/ports/user-service.interface.tmpl", "internal/core/user/ports/user-service.interface.go"},
	"user-service":               {"common/files/internal/core/user/services/user.service.tmpl", "internal/core/user/services/user.service.go"},
	"logger-interface":           {"common/files/internal/core/shared/logger.interface.tmpl", "internal/core/shared/logger.interface.go"},
	"slog-logger":                {"common/files/internal/adapters/loggers/slog/logger.tmpl", "internal/adapters/loggers/slog/logger.go"},
	"api-errors":                 {"common/files/internal/adapters/api/errors.tmpl", "internal/adapters/api/errors.go"},
	"api-response":               {"common/files/internal/adapters/api/response.tmpl", "internal/adapters/api/response.go"},
	"api-user":                   {"common/files/internal/adapters/api/user.tmpl", "internal/adapters/api/user.go"},
	"openapi-spec":               {"common/files/internal/adapters/api/openapi.tmpl", "internal/adapters/api/openapi.yaml"},
	"openapi-serve":              {"common/files/internal/adapters/api/openapi-serve.tmpl", "internal/adapters/api/openapi.go"},
	"configs":                    {"common/files/configs/configs.tmpl", "configs/configs.go"},
	"user-events":                {"common/files/internal/core/user/domain/events.tmpl", "internal/core/user/domain/events.go"},
	"events":                     {"common/files/internal/adapters/events/events.tmpl", "internal/adapters/events/events.go"},
	"event-publisher-interface":  {"common/files/internal/core/user/ports/event-publisher.interface.tmpl", "internal/core/user/ports/event-publisher.interface.go"},
	"http-main":                  {"common/files/cmd/http-main.tmpl", "cmd/{{.Binary}}/main.go"},
	"http-server":                {"common/files/cmd/server/server.tmpl", "cmd/{{.Binary}}/server/server.go"},
	"hash-password-cmd":          {"common/files/cmd/hashpassword/main.tmpl", "cmd/{{.Binary}}/hashpassword/main.go"},

	"hello-world-main": {"hello-world/files/cmd/main.tmpl", "cmd/{{.Binary}}/main.go"},

	"api-rest-routes": {"api/files/internal/adapters/handlers/rest/routes.tmpl", "internal/adapters/handlers/rest/routes.go"},
	"api-rest-users":  {"api/files/internal/adapters/handlers/rest/users.tmpl", "internal/adapters/handlers/rest/users.go"},
	"api-readme":      {"api/files/readme/rest-readme.tmpl", "README.md"},
	"graphql-readme":  {"api/files/readme/graphql-readme.tmpl", "README.md"},
	"api-env":         {"api/files/env.tmpl", ".env"},
	"graphql-schema":  {"api/files/internal/adapters/handlers/graphql/graphql.tmpl", "internal/adapters/handlers/graphql/graphql.go"},
	"graphql-sdl":     {"api/files/internal/adapters/handlers/graphql/schema.tmpl", "internal/adapters/handlers/graphql/schema.graphql"},
	"grpc-readme":     {"api/files/readme/grpc-readme.tmpl", "README.md"},
	"grpc-handler":    {"api/files/internal/adapters/handlers/grpc/users.tmpl", "internal/adapters/handlers/grpc/users.go"},
	"grpc-proto":      {"api/files/proto/user/v1/user.proto.tmpl", "proto/user/v1/user.proto"},
	"grpc-pb":         {"api/files/internal/adapters/proto/user/v1/user.pb.tmpl", "internal/adapters/proto/user/v1/user.pb.go"},
	"grpc-connect":    {"api/files/internal/adapters/proto/user/v1/user.connect.tmpl", "internal/adapters/proto/user/v1/user.connect.go"},
	"buf-yaml":        {"api/files/buf.tmpl", "buf.yaml"},
	"buf-gen-yaml":    {"api/files/buf.gen.tmpl", "buf.gen.yaml"},

	"dynamodb-env":         {"database/files/env/env-dynamodb.tmpl", ".env"},
	"dynamodb-repository":  {"database/files/internal/adapters/repositories/dynamodb/repository.tmpl", "internal/adapters/repositories/dynamodb/repository.go"},
	"dynamodb-readme":      {"database/files/readme/readme-dynamodb.tmpl", "README.md"},
	"mongodb-env":          {"database/files/env/env-mongodb.tmpl", ".env"},
	"mongodb-repository":   {"database/files/internal/adapters/repositories/mongodb/repository.tmpl", "internal/adapters/repositories/mongodb/repository.go"},
	"mongodb-readme":       {"database/files/readme/readme-mongodb.tmpl", "README.md"},
	"mysql-env":            {"database/files/env/env-mysql.tmpl", ".env"},
	"mysql-repository":     {"database/files/internal/adapters/repositories/mysql/repository.tmpl", "internal/adapters/repositories/mysql/repository.go"},
	"mysql-readme":         {"database/files/readme/readme-mysql.tmpl", "README.md"},
	"postgres-env":         {"database/files/env/env-postgres.tmpl", ".env"},
	"postgres-repository":  {"database/files/internal/adapters/repositories/postgres/repository.tmpl", "internal/adapters/repositories/postgres/repository.go"},
	"postgres-readme":      {"database/files/readme/readme-postgres.tmpl", "README.md"},
	"sqlite-env":           {"database/files/env/env-sqlite.tmpl", ".env"},
	"sqlite-repository":    {"database/files/internal/adapters/repositories/sqlite/repository.tmpl", "internal/adapters/repositories/sqlite/repository.go"},
	"sqlite-readme":        {"database/files/readme/readme-sqlite.tmpl", "README.md"},
	"cassandra-env":        {"database/files/env/env-cassandra.tmpl", ".env"},
	"cassandra-repository": {"database/files/internal/adapters/repositories/cassandra/repository.tmpl", "internal/adapters/repositories/cassandra/repository.go"},
	"cassandra-readme":     {"database/files/readme/readme-cassandra.tmpl", "README.md"},

	"web-app-readme":              {"web-app/files/readme/readme.tmpl", "README.md"},
	"web-app-env":                 {"web-app/files/env.tmpl", ".env"},
	"web-app-routes":              {"web-app/files/internal/adapters/handlers/web/routes.tmpl", "internal/adapters/handlers/web/routes.go"},
	"web-app-users":               {"web-app/files/internal/adapters/handlers/web/users.tmpl", "internal/adapters/handlers/web/users.go"},
	"web-app-users-html-template": {"web-app/files/assets/users.tmpl", "internal/web/templates/users.html"},
	"web-app-user-html-template":  {"web-app/files/assets/user.tmpl", "internal/web/templates/user.html"},
	"web-app-error-html-template": {"web-app/files/assets/error.tmpl", "internal/web/templates/error.html"},
	"web-app-styles":              {"web-app/files/assets/styles.tmpl", "internal/web/static/styles.css"},
	"web-app-embed":               {"web-app/files/internal/web/web.tmpl", "internal/web/web.go"},

	"worker-main":                  {"microservice/files/cmd/main.tmpl", "cmd/{{.Binary}}/main.go"},
	"redis-microservice-readme":    {"microservice/files/readme/readme-redis.tmpl", "README.md"},
	"redis-microservice-env":       {"microservice/files/env/env-redis.tmpl", ".env"},
	"redis-microservice-broker":    {"microservice/files/internal/adapters/brokers/redis/redis.tmpl", "internal/adapters/brokers/redis/redis.go"},
	"kafka-microservice-readme":    {"microservice/files/readme/readme-kafka.tmpl", "README.md"},
	"kafka-microservice-env":       {"microservice/files/env/env-kafka.tmpl", ".env"},
	"kafka-microservice-broker":    {"microservice/files/internal/adapters/brokers/kafka/kafka.tmpl", "internal/adapters/brokers/kafka/kafka.go"},
	"rabbitmq-microservice-readme": {"microservice/files/readme/readme-rabbitmq.tmpl", "README.md"},
	"rabbitmq-microservice-env":    {"microservice/files/env/env-rabbitmq.tmpl", ".env"},
	"rabbitmq-microservice-broker": {"microservice/files/internal/adapters/brokers/rabbitmq/rabbitmq.tmpl", "internal/adapters/brokers/rabbitmq/rabbitmq.go"},
}

var verbatim = map[string]bool{
	"grpc-pb":      true,
	"grpc-connect": true,
}

func Verbatim(key string) bool {
	return verbatim[key]
}

func Lookup(key string) ([]byte, string, error) {
	t, ok := registry[key]
	if !ok {
		return nil, "", fmt.Errorf("unknown template %q", key)
	}
	content, err := files.ReadFile(t.src)
	if err != nil {
		return nil, "", fmt.Errorf("template %q: %w", key, err)
	}
	return content, t.out, nil
}

func Output(source string) (string, bool, bool) {
	for key, t := range registry {
		if t.src == source {
			return t.out, verbatim[key], true
		}
	}
	return "", false, false
}
