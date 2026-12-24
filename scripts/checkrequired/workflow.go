package main

import (
	"errors"
	"fmt"
	"os"
	"path"
	"slices"
	"strings"

	"go.yaml.in/yaml/v3"
)

type workflow struct {
	file          string
	onPullRequest bool
	filter        string
	jobs          []job
}

type job struct {
	name      string
	key       string
	condition string
	needs     []string
	unnamable string
}

type rawJob struct {
	Name     string    `yaml:"name"`
	If       string    `yaml:"if"`
	Needs    oneOrMore `yaml:"needs"`
	Uses     string    `yaml:"uses"`
	Strategy yaml.Node `yaml:"strategy"`
}

type trigger struct {
	Types          oneOrMore `yaml:"types"`
	Branches       oneOrMore `yaml:"branches"`
	BranchesIgnore oneOrMore `yaml:"branches-ignore"`
	Paths          oneOrMore `yaml:"paths"`
	PathsIgnore    oneOrMore `yaml:"paths-ignore"`
}

type oneOrMore []string

func (values *oneOrMore) UnmarshalYAML(node *yaml.Node) error {
	if node.Kind == yaml.ScalarNode {
		*values = oneOrMore{node.Value}
		return nil
	}
	return node.Decode((*[]string)(values))
}

func readWorkflows(folder string) ([]workflow, error) {
	entries, err := os.ReadDir(folder)
	if err != nil {
		return nil, err
	}
	var workflows []workflow
	for _, entry := range entries {
		if extension := path.Ext(entry.Name()); extension != ".yml" && extension != ".yaml" {
			continue
		}
		file := path.Join(folder, entry.Name())
		data, err := os.ReadFile(file)
		if err != nil {
			return nil, err
		}
		read, err := parseWorkflow(file, data)
		if err != nil {
			return nil, fmt.Errorf("%s: %w", file, err)
		}
		workflows = append(workflows, read)
	}
	if len(workflows) == 0 {
		return nil, fmt.Errorf("%s holds no workflow", folder)
	}
	return workflows, nil
}

func parseWorkflow(file string, data []byte) (workflow, error) {
	var raw struct {
		On   yaml.Node         `yaml:"on"`
		Jobs map[string]rawJob `yaml:"jobs"`
	}
	if err := yaml.Unmarshal(data, &raw); err != nil {
		return workflow{}, err
	}
	if len(raw.Jobs) == 0 {
		return workflow{}, errors.New("it has no jobs")
	}
	events, err := readEvents(&raw.On)
	if err != nil {
		return workflow{}, err
	}

	read := workflow{file: file}
	for _, event := range []string{"pull_request", "pull_request_target"} {
		settings, ok := events[event]
		if !ok {
			continue
		}
		var filters trigger
		if err := settings.Decode(&filters); err != nil {
			return workflow{}, err
		}
		read.onPullRequest = true
		if filter := filters.narrowedBy(); filter != "" {
			read.filter = filter
		}
	}
	for key, raw := range raw.Jobs {
		read.jobs = append(read.jobs, newJob(key, raw))
	}
	slices.SortFunc(read.jobs, func(a, b job) int { return strings.Compare(a.key, b.key) })
	return read, nil
}

func readEvents(on *yaml.Node) (map[string]yaml.Node, error) {
	events := map[string]yaml.Node{}
	if on.Kind == yaml.MappingNode {
		return events, on.Decode(&events)
	}
	if on.IsZero() {
		return nil, errors.New("it has no events under on")
	}
	var names oneOrMore
	if err := on.Decode(&names); err != nil {
		return nil, err
	}
	for _, name := range names {
		events[name] = yaml.Node{}
	}
	return events, nil
}

func (t trigger) narrowedBy() string {
	missing := func(kind string) bool { return !slices.Contains(t.Types, kind) }
	switch {
	case t.Paths != nil:
		return "paths"
	case t.PathsIgnore != nil:
		return "paths-ignore"
	case t.BranchesIgnore != nil:
		return "branches-ignore"
	case t.Branches != nil && !slices.Equal(t.Branches, oneOrMore{"main"}):
		return "branches"
	case t.Types != nil && slices.ContainsFunc([]string{"opened", "synchronize", "reopened"}, missing):
		return "types"
	}
	return ""
}

func newJob(key string, raw rawJob) job {
	read := job{name: raw.Name, key: key, condition: raw.If, needs: raw.Needs}
	if read.name == "" {
		read.name = key
	}
	switch {
	case raw.Uses != "":
		read.unnamable = "a reusable workflow"
	case !raw.Strategy.IsZero():
		read.unnamable = "a strategy"
	case strings.Contains(read.name, "${{"):
		read.unnamable = "an expression in its name"
	}
	return read
}

func (j job) alwaysRuns() bool {
	condition := strings.TrimPrefix(strings.TrimSpace(j.condition), "${{")
	return strings.TrimSpace(strings.TrimSuffix(condition, "}}")) == "always()"
}
