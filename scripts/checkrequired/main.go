package main

import (
	"fmt"
	"os"
)

const (
	rulesetFile    = ".github/rulesets/main.json"
	workflowFolder = ".github/workflows"
)

func main() {
	required, err := readRequired(rulesetFile)
	if err != nil {
		fail(err)
	}
	workflows, err := readWorkflows(workflowFolder)
	if err != nil {
		fail(err)
	}

	problems, reported := compare(required, workflows)
	for _, problem := range problems {
		fmt.Println(problem)
	}
	if len(problems) > 0 {
		fmt.Printf("Required checks: %d problem(s).\n", len(problems))
		os.Exit(1)
	}
	fmt.Printf("Required checks: the %d checks that pull requests report and the ones %s requires agree.\n", reported, rulesetFile)
}

func fail(err error) {
	fmt.Fprintln(os.Stderr, "Required checks:", err)
	os.Exit(2)
}
