package main

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"slices"
	"strings"
)

type finding struct {
	line    int
	problem string
}

const isComment = "comment"

func main() {
	files, violations, err := check()
	if err != nil {
		fmt.Fprintf(os.Stderr, "nocomments: %v\n", err)
		os.Exit(2)
	}
	if violations > 0 {
		fmt.Fprintf(os.Stderr, "nocomments: %d problem(s) in %d files\n", violations, files)
		os.Exit(1)
	}
	fmt.Printf("nocomments: %d files, no comments\n", files)
}

func check() (int, int, error) {
	root, err := git("rev-parse", "--show-toplevel")
	if err != nil {
		return 0, 0, err
	}
	if err := os.Chdir(strings.TrimSuffix(root, "\n")); err != nil {
		return 0, 0, err
	}
	paths, err := repositoryFiles()
	if err != nil {
		return 0, 0, err
	}
	violations := 0
	for _, path := range paths {
		findings, err := checkFile(path)
		if err != nil {
			return 0, 0, err
		}
		slices.SortStableFunc(findings, func(a, b finding) int { return a.line - b.line })
		for _, f := range findings {
			fmt.Printf("%s:%d: %s\n", path, f.line, f.problem)
		}
		violations += len(findings)
	}
	return len(paths), violations, nil
}

func repositoryFiles() ([]string, error) {
	listed, err := git("ls-files", "-z", "--cached", "--others", "--exclude-standard", "--deduplicate")
	if err != nil {
		return nil, err
	}
	deleted, err := git("ls-files", "-z", "--deleted")
	if err != nil {
		return nil, err
	}
	gone := strings.Split(deleted, "\x00")
	paths := slices.DeleteFunc(strings.Split(listed, "\x00"), func(path string) bool {
		return path == "" || slices.Contains(gone, path)
	})
	if len(paths) == 0 {
		return nil, errors.New("git lists no files to check")
	}
	return paths, nil
}

func checkFile(path string) ([]finding, error) {
	info, err := os.Lstat(path)
	if err != nil {
		return nil, err
	}
	if !info.Mode().IsRegular() {
		return []finding{{1, "not a regular file, so it can't be checked"}}, nil
	}
	content, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	scan := scannerFor(path, string(content))
	if scan == nil {
		return []finding{{1, "unknown file type: teach internal/nocomments to read it"}}, nil
	}
	return scan(string(content)), nil
}

func git(args ...string) (string, error) {
	var stdout, stderr bytes.Buffer
	command := exec.Command("git", args...)
	command.Stdout = &stdout
	command.Stderr = &stderr
	if err := command.Run(); err != nil {
		return "", fmt.Errorf("git %s: %w: %s", strings.Join(args, " "), err, strings.TrimSpace(stderr.String()))
	}
	return stdout.String(), nil
}
