package templates

import (
	"go/parser"
	"go/token"
	"regexp"
	"strings"
	"testing"
	"text/template"

	"github.com/bezmoradi/gopamin/internal/project"
	"go.yaml.in/yaml/v3"
)

type sampleProject = project.Project

func TestAllTemplatesRenderAndParse(t *testing.T) {
	p := sampleProject{
		Name:        "example.com/app",
		APIStyle:    "rest",
		Broker:      "kafka",
		Database:    "mysql",
		ProjectType: "api",
		Path:        "/tmp/app",
		GoVersion:   "1.27.1",
	}

	for key := range registry {
		content, filename := mustLookup(t, key)
		tmpl, err := template.New(filename).Parse(string(content))
		if err != nil {
			t.Errorf("template %q (%s): parse error: %v", key, filename, err)
			continue
		}

		var sb strings.Builder
		if err := tmpl.Execute(&sb, p); err != nil {
			t.Errorf("template %q (%s): execute error: %v", key, filename, err)
			continue
		}
		if strings.HasSuffix(filename, ".go") {
			if _, err := parser.ParseFile(token.NewFileSet(), filename, sb.String(), parser.AllErrors); err != nil {
				t.Errorf("template %q (%s): rendered Go does not parse: %v", key, filename, err)
			}
		}
	}
}

func TestAgentsTemplateRendersPerType(t *testing.T) {
	content, filename := mustLookup(t, "agents")
	tmpl, err := template.New(filename).Parse(string(content))
	if err != nil {
		t.Fatalf("agents template parse error: %v", err)
	}

	cases := []struct {
		p    sampleProject
		want string
	}{
		{sampleProject{ProjectType: "api", APIStyle: "rest", Database: "postgres", Broker: "kafka", Name: "x"}, "## HTTP API"},
		{sampleProject{ProjectType: "api", APIStyle: "graphql", Database: "mysql", Name: "x"}, "## GraphQL API"},
		{sampleProject{ProjectType: "api", APIStyle: "grpc", Database: "postgres", Broker: "kafka", Auth: "jwt", Name: "x"}, "## gRPC API"},
		{sampleProject{ProjectType: "web-app", Database: "mongodb", Name: "x"}, "## Web UI"},
		{sampleProject{ProjectType: "worker", Broker: "redis", Name: "x"}, "## Events"},
		{sampleProject{ProjectType: "worker", Broker: "rabbitmq", Database: "postgres", Name: "x"}, "## Events"},
		{sampleProject{ProjectType: "hello-world", Name: "x"}, "## What this project is"},
	}

	for _, c := range cases {
		name := c.p.ProjectType + "/" + c.p.APIStyle + "/" + c.p.Broker + "/" + c.p.Database
		var sb strings.Builder
		if err := tmpl.Execute(&sb, c.p); err != nil {
			t.Errorf("%s: execute error: %v", name, err)
			continue
		}
		out := sb.String()
		if len(strings.TrimSpace(out)) == 0 {
			t.Errorf("%s: rendered AGENTS.md is empty", name)
		}
		if !strings.Contains(out, c.want) {
			t.Errorf("%s: rendered AGENTS.md missing expected section %q", name, c.want)
		}
	}
}

type archConfig struct {
	Version    int                       `yaml:"version"`
	Components map[string]map[string]any `yaml:"components"`
	Deps       map[string]struct {
		MayDependOn []string `yaml:"mayDependOn"`
	} `yaml:"deps"`
}

func TestGeneratedProtoCodeMatchesBufPins(t *testing.T) {
	pb, _ := mustLookup(t, "grpc-pb")
	bufGen, _ := mustLookup(t, "buf-gen-yaml")
	header := regexp.MustCompile(`(?m)^//\s+protoc-gen-go (v\S+)$`).FindSubmatch(pb)
	if header == nil {
		t.Fatal("user.pb.tmpl has no protoc-gen-go version line")
	}
	pin := "google.golang.org/protobuf/cmd/protoc-gen-go@" + string(header[1])
	if !strings.Contains(string(bufGen), pin) {
		t.Errorf("buf.gen.tmpl must run %s, the generator that wrote user.pb.tmpl", pin)
	}
	for _, key := range []string{"grpc-pb", "grpc-connect"} {
		content, _ := mustLookup(t, key)
		if !Verbatim(key) {
			t.Errorf("%s holds generator output and must be copied verbatim", key)
		}
		if strings.Contains(string(content), "example.com") || strings.Contains(string(content), "{{") {
			t.Errorf("%s must not depend on the module path or hold template actions", key)
		}
	}
}

func TestArchLintTemplateRendersValidConfig(t *testing.T) {
	content, filename := mustLookup(t, "arch-lint")
	tmpl, err := template.New(filename).Parse(string(content))
	if err != nil {
		t.Fatalf("arch-lint template parse error: %v", err)
	}

	shapes := []sampleProject{
		{ProjectType: "api", APIStyle: "rest", Broker: "kafka", Database: "postgres"},
		{ProjectType: "api", APIStyle: "graphql", Database: "mysql"},
		{ProjectType: "api", APIStyle: "grpc", Database: "postgres", Broker: "kafka", Auth: "jwt", Observability: "otel"},
		{ProjectType: "api", APIStyle: "rest"},
		{ProjectType: "api", APIStyle: "mcp"},
		{ProjectType: "api", APIStyle: "mcp", Broker: "redis", Database: "sqlite", Auth: "jwt", Observability: "otel", Audit: true},
		{ProjectType: "web-app", Database: "mongodb"},
		{ProjectType: "web-app", Broker: "redis"},
		{ProjectType: "worker", Broker: "rabbitmq", Database: "postgres"},
		{ProjectType: "worker", Broker: "kafka"},

		{ProjectType: "hello-world"},
		{ProjectType: "api", APIStyle: "rest", Database: "postgres", Observability: "otel"},
		{ProjectType: "worker", Broker: "kafka", Observability: "otel"},
	}

	always := []string{"shared", "loggers", "configs", "cmd"}

	for _, p := range shapes {
		name := p.ProjectType + "/" + p.APIStyle + "/" + p.Broker + "/" + p.Database
		var sb strings.Builder
		if err := tmpl.Execute(&sb, p); err != nil {
			t.Errorf("%s: execute error: %v", name, err)
			continue
		}

		var cfg archConfig
		if err := yaml.Unmarshal([]byte(sb.String()), &cfg); err != nil {
			t.Errorf("%s: rendered config is not valid YAML: %v\n%s", name, err, sb.String())
			continue
		}
		if cfg.Version != 3 {
			t.Errorf("%s: expected version 3, got %d", name, cfg.Version)
		}
		if len(cfg.Components) == 0 {
			t.Errorf("%s: no components declared", name)
		}
		required := always
		if p.ProjectType == "hello-world" {
			required = []string{"cmd"}
		}
		for _, c := range required {
			if _, ok := cfg.Components[c]; !ok {
				t.Errorf("%s: expected component %q to always be present", name, c)
			}
		}
		for comp, rule := range cfg.Deps {
			if _, ok := cfg.Components[comp]; !ok {
				t.Errorf("%s: deps entry %q has no matching component", name, comp)
			}
			for _, dep := range rule.MayDependOn {
				if _, ok := cfg.Components[dep]; !ok {
					t.Errorf("%s: component %q mayDependOn undeclared component %q", name, comp, dep)
				}
			}
		}
	}
}

func mustLookup(t *testing.T, key string) ([]byte, string) {
	t.Helper()
	content, out, err := Lookup(key)
	if err != nil {
		t.Fatal(err)
	}
	return content, out
}
