package main

import (
	"encoding/json"
	"fmt"
	"os"
)

type ruleset struct {
	Rules []struct {
		Parameters struct {
			Checks []struct {
				Context string `json:"context"`
			} `json:"required_status_checks"`
		} `json:"parameters"`
	} `json:"rules"`
}

func readRequired(file string) ([]string, error) {
	data, err := os.ReadFile(file)
	if err != nil {
		return nil, err
	}
	var rules ruleset
	if err := json.Unmarshal(data, &rules); err != nil {
		return nil, fmt.Errorf("%s: %w", file, err)
	}
	var names []string
	for _, rule := range rules.Rules {
		for _, check := range rule.Parameters.Checks {
			names = append(names, check.Context)
		}
	}
	if len(names) == 0 {
		return nil, fmt.Errorf("%s requires no check", file)
	}
	return names, nil
}
