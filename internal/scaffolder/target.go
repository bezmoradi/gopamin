package scaffolder

import (
	"errors"
	"fmt"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

type target struct {
	path    string
	created bool
	hasGit  bool
}

func TargetDirProblem(dir string) string {
	path := filepath.Clean(dir)
	info, err := os.Lstat(path)
	switch {
	case errors.Is(err, fs.ErrNotExist):
		return ""
	case err != nil:
		return err.Error()
	case info.Mode()&fs.ModeSymlink != 0:
		return fmt.Sprintf("The --dir folder %q is a symbolic link; give the folder it points to", dir)
	case !info.IsDir():
		return fmt.Sprintf("The --dir path %q is not a folder", dir)
	}
	entries, err := os.ReadDir(path)
	if err != nil {
		return err.Error()
	}
	for _, e := range entries {
		if e.Name() != ".git" || e.Type()&fs.ModeSymlink != 0 {
			return fmt.Sprintf("The --dir folder %q must be empty apart from .git", dir)
		}
	}
	return ""
}

func prepareTarget(path string) (target, error) {
	if _, err := os.Lstat(path); errors.Is(err, fs.ErrNotExist) {
		if err := os.Mkdir(path, 0755); err != nil {
			return target{}, err
		}
		return target{path: path, created: true}, nil
	}
	_, err := os.Lstat(filepath.Join(path, ".git"))
	if err != nil && !errors.Is(err, fs.ErrNotExist) {
		return target{}, err
	}
	return target{path: path, hasGit: err == nil}, nil
}

func (t target) remove() error {
	if t.created {
		return os.RemoveAll(t.path)
	}
	entries, err := os.ReadDir(t.path)
	if err != nil {
		return err
	}
	var errs []error
	for _, e := range entries {
		if t.hasGit && e.Name() == ".git" {
			continue
		}
		errs = append(errs, os.RemoveAll(filepath.Join(t.path, e.Name())))
	}
	return errors.Join(errs...)
}

func gitUserName(dir string) string {
	command := exec.Command("git", "config", "--get", "user.name")
	command.Dir = dir
	out, err := command.Output()
	if err != nil {
		return ""
	}
	name, _, _ := strings.Cut(string(out), "\n")
	return strings.TrimSpace(name)
}
