package project

import (
	"regexp"
	"slices"
	"strings"
)

var majorVersion = regexp.MustCompile(`^v[0-9]+$`)

var ignoredByGo = []string{"testdata", "vendor"}

var generatedRootEntries = []string{
	"agents.md",
	"buf.gen.yaml",
	"buf.yaml",
	"cmd",
	"configs",
	"docker-compose.yml",
	"dockerfile",
	"go.mod",
	"go.sum",
	"internal",
	"license",
	"makefile",
	"migrations",
	"proto",
	"readme.md",
}

type Project struct {
	Database      string
	APIStyle      string
	Broker        string
	Name          string
	Path          string
	ProjectType   string
	GoVersion     string
	CI            string
	Observability string
	Auth          string
	OpenAPI       string
	Audit         bool
	Generator     string
	Year          int
	Author        string
	Secrets       Secrets
}

type Secrets struct {
	JWTSecret            string
	AdminPasswordHash    string
	DemoPasswordHash     string
	DatabasePassword     string
	DatabaseRootPassword string
	BrokerPassword       string
}

var containerizedDatabases = map[string]bool{
	"mysql":     true,
	"postgres":  true,
	"mongodb":   true,
	"dynamodb":  true,
	"cassandra": true,
}

func (p Project) PublishesEvents() bool {
	return p.HasHTTP() && p.Broker != ""
}

func (p Project) Transactional() bool {
	return p.HasHTTP() && p.IsRelational()
}

func (p Project) UsesOutbox() bool {
	return p.PublishesEvents() && p.Transactional()
}

func (p Project) PublishesDirectly() bool {
	return p.PublishesEvents() && !p.Transactional()
}

func (p Project) TracesDatabase() bool {
	return p.HasObservability() && p.Database != ""
}

func (p Project) HasHTTP() bool {
	return p.ProjectType == "api" || p.ProjectType == "web-app"
}

func (p Project) Slug() string {
	return p.Name[strings.LastIndex(p.Name, "/")+1:]
}

func (p Project) Binary() string {
	for _, elem := range slices.Backward(strings.Split(p.Name, "/")) {
		name := strings.ToLower(strings.TrimSuffix(strings.TrimLeft(elem, "._-"), ".go"))
		if name == "" || majorVersion.MatchString(name) {
			continue
		}
		if slices.Contains(ignoredByGo, name) || slices.Contains(generatedRootEntries, name) {
			return name + "-app"
		}
		return name
	}
	return "app"
}

func (p Project) HasContainerizedBackend() bool {
	return containerizedDatabases[p.Database] || p.Broker != ""
}

func (p Project) HasCompose() bool {
	return p.HasContainerizedBackend() || p.HasObservability()
}

func (p Project) ComposeServices() string {
	var services []string
	if containerizedDatabases[p.Database] {
		services = append(services, p.Database)
	}
	if p.Broker != "" {
		services = append(services, p.Broker)
	}
	if p.HasObservability() {
		services = append(services, "otel-collector")
	}
	return strings.Join(services, " + ")
}

func (p Project) IsRelational() bool {
	switch p.Database {
	case "postgres", "mysql", "sqlite":
		return true
	}
	return false
}

func (p Project) HasObservability() bool {
	return p.Observability == "otel"
}

func (p Project) HasAuth() bool {
	return p.Auth == "jwt"
}

func (p Project) HasOpenAPI() bool {
	return p.OpenAPI == "swagger" && p.IsREST()
}

func (p Project) IsREST() bool {
	return p.ProjectType == "api" && p.APIStyle == "rest"
}

func (p Project) IsGraphQL() bool {
	return p.ProjectType == "api" && p.APIStyle == "graphql"
}

func (p Project) IsGRPC() bool {
	return p.ProjectType == "api" && p.APIStyle == "grpc"
}

func (p Project) IsMCP() bool {
	return p.ProjectType == "api" && p.APIStyle == "mcp"
}

func (p Project) Flags() [][2]string {
	flags := [][2]string{
		{"name", p.Name},
		{"type", p.ProjectType},
		{"api-style", p.APIStyle},
		{"broker", p.Broker},
		{"database", p.Database},
		{"ci", p.CI},
		{"observability", p.Observability},
		{"auth", p.Auth},
		{"openapi", p.OpenAPI},
	}
	if p.Audit {
		flags = append(flags, [2]string{"audit", "true"})
	}
	return slices.DeleteFunc(flags, func(flag [2]string) bool { return flag[1] == "" })
}

func (p Project) Handlers() string {
	switch p.ProjectType {
	case "api":
		return p.APIStyle
	case "web-app":
		return "web"
	}
	return ""
}
