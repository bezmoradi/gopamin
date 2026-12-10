package scaffolder

var workerRecipes = map[string][]string{
	"kafka":    {"github.com/segmentio/kafka-go"},
	"rabbitmq": {"github.com/rabbitmq/amqp091-go"},
	"redis":    {"github.com/redis/go-redis/v9"},
}

func buildWorker(g *generator) {
	g.readme = append(g.readme, g.p.Broker+"-microservice-readme")
	if g.p.Database != "" {
		buildDatabase(g, g.p.Database)
	} else {
		g.file("user")
	}
	g.file("worker-main")
}
