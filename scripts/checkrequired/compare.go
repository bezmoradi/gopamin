package main

import (
	"fmt"
	"slices"
)

func compare(required []string, workflows []workflow) (problems []string, reported int) {
	add := func(format string, values ...any) {
		problems = append(problems, fmt.Sprintf(format, values...))
	}

	foundIn := map[string]string{}
	runsOnPullRequests := map[string]bool{}
	for _, w := range workflows {
		for _, j := range w.jobs {
			isRequired := slices.Contains(required, j.name)
			if isRequired {
				if other, ok := foundIn[j.name]; ok {
					add("%s: %q has the same name as a job in %s, so one could pass for the other. Give each its own name.", w.file, j.name, other)
				}
				foundIn[j.name] = w.file
			}
			if !w.onPullRequest {
				continue
			}
			reported++
			if j.unnamable != "" {
				add("%s: %q has %s, so its check's name can't be known. Write one job for each check.", w.file, j.name, j.unnamable)
				continue
			}
			runsOnPullRequests[j.name] = true
			if !isRequired {
				if !w.answersFor(j, required) {
					add("%s: %q runs on pull requests but isn't required, so a pull request can merge while it fails. Add it to %s.", w.file, j.name, rulesetFile)
				}
				continue
			}
			if j.condition != "" && !j.alwaysRuns() {
				add("%s: %q can be skipped by its if, and GitHub counts a skipped check as passed. Remove the if.", w.file, j.name)
			}
			if w.filter != "" {
				add("%s: %q doesn't run on every pull request, because of its workflow's %s filter, and one without it would wait for it forever. Remove the filter.", w.file, j.name, w.filter)
			}
		}
	}

	for _, name := range required {
		if !runsOnPullRequests[name] {
			add("%s: %q is required, but no job that runs on pull requests has that name, so every pull request would wait for it forever.", rulesetFile, name)
		}
	}
	return problems, reported
}

func (w workflow) answersFor(covered job, required []string) bool {
	return slices.ContainsFunc(w.jobs, func(j job) bool {
		return slices.Contains(required, j.name) && j.alwaysRuns() && slices.Contains(j.needs, covered.key)
	})
}
