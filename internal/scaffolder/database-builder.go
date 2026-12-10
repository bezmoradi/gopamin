package scaffolder

var databaseRecipes = map[string]databaseRecipe{
	"mysql":    {"mysql-repository", []string{"github.com/go-sql-driver/mysql"}},
	"postgres": {"postgres-repository", []string{"github.com/jackc/pgx/v5"}},
	"mongodb":  {"mongodb-repository", []string{"go.mongodb.org/mongo-driver/v2"}},
	"dynamodb": {"dynamodb-repository", []string{
		"github.com/google/uuid",
		"github.com/aws/aws-sdk-go-v2",
		"github.com/aws/aws-sdk-go-v2/config",
		"github.com/aws/aws-sdk-go-v2/credentials",
		"github.com/aws/aws-sdk-go-v2/service/dynamodb",
		"github.com/aws/aws-sdk-go-v2/feature/dynamodb/attributevalue",
	}},
	"sqlite":    {"sqlite-repository", []string{"modernc.org/sqlite", "github.com/golang-migrate/migrate/v4"}},
	"cassandra": {"cassandra-repository", []string{"github.com/apache/cassandra-gocql-driver/v2"}},
	"memory":    {"memory-repository", []string{"github.com/google/uuid"}},
}
