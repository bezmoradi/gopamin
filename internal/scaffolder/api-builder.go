package scaffolder

type apiRecipe struct {
	readme   string
	files    []string
	packages []string
}

var apiRecipes = map[string]apiRecipe{
	"rest": {
		readme: "api-readme",
		files:  []string{"api-rest-routes", "api-rest-users", "api-errors", "api-response", "api-user"},
	},
	"graphql": {
		readme:   "graphql-readme",
		files:    []string{"graphql-schema", "graphql-sdl"},
		packages: []string{"github.com/graph-gophers/graphql-go"},
	},
	"mcp": {
		readme:   "mcp-readme",
		files:    []string{"mcp-handler"},
		packages: []string{"github.com/modelcontextprotocol/go-sdk"},
	},
	"grpc": {
		readme: "grpc-readme",
		files:  []string{"grpc-handler", "grpc-proto", "grpc-pb", "grpc-connect", "buf-yaml", "buf-gen-yaml"},
		packages: []string{
			"connectrpc.com/connect/v2",
			"connectrpc.com/grpchealth/v2",
			"connectrpc.com/grpcreflect/v2",
			"google.golang.org/protobuf",
		},
	},
}

func buildAPI(g *generator) {
	recipe := apiRecipes[g.p.APIStyle]
	g.env = append(g.env, "api-env")
	g.readme = append(g.readme, recipe.readme)

	database := g.p.Database
	if database == "" {
		database = "memory"
	}
	buildDatabase(g, database)

	g.file("http-main")
	g.file("http-server")
	for _, key := range recipe.files {
		g.file(key)
	}
	g.file("health-handler")
	g.file("middleware")
	g.need(recipe.packages...)
}
