package scaffolder

func buildWebApp(g *generator) {
	g.env = append(g.env, "web-app-env")
	g.readme = append(g.readme, "web-app-readme")

	database := g.p.Database
	if database == "" {
		database = "memory"
	}
	buildDatabase(g, database)

	for _, key := range []string{
		"http-main",
		"http-server",
		"web-app-routes",
		"web-app-users",
		"health-handler",
		"middleware",
		"web-app-styles",
		"web-app-users-html-template",
		"web-app-user-html-template",
		"web-app-error-html-template",
		"web-app-embed",
	} {
		g.file(key)
	}
}
