package scaffolder

import (
	"fmt"
	"sort"
)

var modulePins = map[string]string{
	"github.com/joho/godotenv": "v1.5.1",

	"github.com/graph-gophers/graphql-go": "v1.11.2",

	"github.com/modelcontextprotocol/go-sdk": "v1.9.1",

	"connectrpc.com/connect/v2":     "v2.1.0",
	"connectrpc.com/grpchealth/v2":  "v2.1.0",
	"connectrpc.com/grpcreflect/v2": "v2.0.0",
	"connectrpc.com/otelconnect":    "v0.12.0",

	"github.com/google/uuid":                      "v1.6.0",
	"github.com/go-sql-driver/mysql":              "v1.11.0",
	"github.com/jackc/pgx/v5":                     "v5.13.0",
	"go.mongodb.org/mongo-driver/v2":              "v2.10.1",
	"modernc.org/sqlite":                          "v1.64.0",
	"github.com/golang-migrate/migrate/v4":        "v4.20.1",
	"github.com/apache/cassandra-gocql-driver/v2": "v2.2.0",

	"github.com/aws/aws-sdk-go-v2":                                 "v1.49.1",
	"github.com/aws/aws-sdk-go-v2/config":                          "v1.33.28",
	"github.com/aws/aws-sdk-go-v2/credentials":                     "v1.21.9",
	"github.com/aws/aws-sdk-go-v2/service/dynamodb":                "v1.74.5",
	"github.com/aws/aws-sdk-go-v2/feature/dynamodb/attributevalue": "v1.21.27",

	"github.com/segmentio/kafka-go":  "v0.4.51",
	"github.com/rabbitmq/amqp091-go": "v1.17.0",
	"github.com/redis/go-redis/v9":   "v9.24.1",

	"go.opentelemetry.io/otel":                                          "v1.48.0",
	"go.opentelemetry.io/otel/sdk":                                      "v1.48.0",
	"go.opentelemetry.io/otel/sdk/metric":                               "v1.48.0",
	"go.opentelemetry.io/otel/exporters/otlp/otlptrace/otlptracegrpc":   "v1.48.0",
	"go.opentelemetry.io/otel/exporters/otlp/otlpmetric/otlpmetricgrpc": "v1.48.0",
	"go.opentelemetry.io/contrib/instrumentation/net/http/otelhttp":     "v0.73.0",
	"go.opentelemetry.io/contrib/instrumentation/runtime":               "v0.73.0",

	"github.com/golang-jwt/jwt/v5": "v5.4.0",
	"github.com/swaggest/swgui":    "v1.8.9",

	"golang.org/x/net":              "v0.64.0",
	"golang.org/x/crypto":           "v0.60.0",
	"golang.org/x/sys":              "v0.50.0",
	"golang.org/x/text":             "v0.44.0",
	"google.golang.org/grpc":        "v1.85.0",
	"google.golang.org/protobuf":    "v1.36.12",
	"github.com/klauspost/compress": "v1.20.5",
}

var securityFloor = []string{
	"golang.org/x/net",
	"golang.org/x/crypto",
	"golang.org/x/sys",
	"golang.org/x/text",
	"google.golang.org/grpc",
	"google.golang.org/protobuf",
	"github.com/klauspost/compress",
}

func pinned(modules []string) ([]string, error) {
	args := make([]string, 0, len(modules))
	var missing []string
	for _, m := range modules {
		v, ok := modulePins[m]
		if !ok {
			missing = append(missing, m)
			continue
		}
		args = append(args, m+"@"+v)
	}
	if len(missing) > 0 {
		sort.Strings(missing)
		return nil, fmt.Errorf("no pinned version for %v (add it to modulePins)", missing)
	}
	return args, nil
}
