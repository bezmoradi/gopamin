package scaffolder

import (
	"bytes"
	"fmt"
	"go/format"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"text/template"
	"time"

	"github.com/bezmoradi/gopamin/internal/templates"
	"github.com/fatih/color"
)

func New(name, dir string, p Project) {
	moduleName := ModulePath(name)
	if dir == "" {
		dir = DirectoryName(name)
	}
	projectPath, err := filepath.Abs(dir)
	if err != nil {
		fmt.Println("Unable to get your current working directory:", err)
		os.Exit(1)
	}

	t, err := prepareTarget(projectPath)
	if err != nil {
		fmt.Println(err)
		os.Exit(1)
	}

	p.Name = moduleName
	p.Path = projectPath
	p.GoVersion = generatedGoVersion
	p.Year = time.Now().Year()
	p.Author = gitUserName(projectPath)

	p.Secrets.DatabasePassword = randomHex(16)
	p.Secrets.DatabaseRootPassword = randomHex(16)
	p.Secrets.BrokerPassword = randomHex(16)

	var demoPassword string
	if p.HasAuth() {
		demoPassword = randomToken(16)
		hash, err := hashPassword(demoPassword)
		if err != nil {
			fmt.Printf("Error generating project: %v\n", err)
			t.remove()
			os.Exit(1)
		}
		p.Secrets.JWTSecret = randomToken(32)
		p.Secrets.AuthPasswordHash = hash
	}

	if err := generate(&p, !t.hasGit); err != nil {
		fmt.Printf("Error generating project: %v\n", err)
		t.remove()
		os.Exit(1)
	}

	if err := goModTidy(p.Path); err != nil {
		fmt.Printf("Error generating project: go mod tidy failed: %v\n", err)
		t.remove()
		os.Exit(1)
	}

	fmt.Printf("%v "+buildSuccessMessage+"\n", p.Name)
	if demoPassword != "" {
		color.Cyan("Demo login for POST /login: username \"admin\", password %q.", demoPassword)
		color.Cyan("This is the only time the password is shown; .env keeps only its hash. Run `make hash-password` to set a new one.")
	}
}

func generate(p *Project, gitInit bool) error {
	g := &generator{p: p}
	buildersMap[p.ProjectType](g)
	buildCommon(g)
	if g.err != nil {
		return g.err
	}

	if gitInit {
		if err := initGit(p.Path); err != nil {
			return err
		}
	}
	if err := initGoMod(p.Name, p.Path); err != nil {
		return err
	}
	if len(g.modules) == 0 {
		return nil
	}
	return goGetPackages(p.Path, append(g.modules, securityFloor...))
}

func IsProjectNameTaken(name string) bool {
	_, err := os.Lstat(DirectoryName(name))
	return err == nil
}

func IsValidProjectName(name string) bool {
	module := ModulePath(name)
	if module == "" {
		return false
	}
	first := module[0]
	return ('a' <= first && first <= 'z') || ('A' <= first && first <= 'Z') || ('0' <= first && first <= '9')
}

func ModulePath(name string) string {
	return replaceNonAlphanumeric(name, "/")
}

func DirectoryName(name string) string {
	return Project{Name: ModulePath(name)}.Binary()
}

func fileGenerator(keys []string, p *Project) error {
	return renderFile(keys, p, "", "")
}

func renderFile(keys []string, p *Project, outName, header string) error {
	var concatenatedContent strings.Builder
	var fileName string
	concatenatedContent.WriteString(header)

	for _, key := range keys {
		content, name, err := templates.Lookup(key)
		if err != nil {
			return err
		}
		fileName = strings.ReplaceAll(name, "{{.Binary}}", p.Binary())
		concatenatedContent.Write(content)
		concatenatedContent.WriteString("\n\n")
	}
	if outName != "" {
		fileName = outName
	}

	if err := os.MkdirAll(filepath.Dir(filepath.Join(p.Path, fileName)), 0755); err != nil {
		return err
	}

	var content []byte
	if len(keys) == 1 && templates.Verbatim(keys[0]) {
		content = []byte(concatenatedContent.String())
	} else {
		tmpl, err := template.New(fileName).Parse(concatenatedContent.String())
		if err != nil {
			return fmt.Errorf("%s: %w", fileName, err)
		}

		var rendered bytes.Buffer
		if err := tmpl.Execute(&rendered, p); err != nil {
			return fmt.Errorf("%s: %w", fileName, err)
		}
		content = rendered.Bytes()
	}
	if strings.HasSuffix(fileName, ".go") {
		formatted, err := format.Source(content)
		if err != nil {
			return fmt.Errorf("%s: generated Go does not parse: %w", fileName, err)
		}
		content = formatted
	}

	mode := os.FileMode(0644)
	if filepath.Base(fileName) == ".env" {
		mode = 0600
	}
	if err := os.WriteFile(filepath.Join(p.Path, fileName), content, mode); err != nil {
		return err
	}

	color.Green(fileName + " created")
	return nil
}

func executeCommand(name string, args []string, dir string) error {
	var stdout, stderr bytes.Buffer

	command := exec.Command(name, args...)
	command.Dir = dir
	command.Stdout = &stdout
	command.Stderr = &stderr

	if err := command.Run(); err != nil {
		if detail := strings.TrimSpace(stderr.String()); detail != "" {
			return fmt.Errorf("%s %s: %w\n%s", name, strings.Join(args, " "), err, detail)
		}
		return fmt.Errorf("%s %s: %w", name, strings.Join(args, " "), err)
	}

	return nil
}

const generatedGoVersion = "1.27.5"

func initGoMod(projectName string, appDir string) error {
	if err := executeCommand("go", []string{"mod", "init", projectName}, appDir); err != nil {
		return err
	}

	if err := executeCommand("go", []string{"mod", "edit", "-go=" + generatedGoVersion}, appDir); err != nil {
		return err
	}

	return nil
}

func initGit(appDir string) error {
	return executeCommand("git", []string{"init"}, appDir)
}

func goModTidy(appDir string) error {
	return executeCommand("go", []string{"mod", "tidy"}, appDir)
}

func goGetPackages(appDir string, modules []string) error {
	if len(modules) == 0 {
		return nil
	}
	args, err := pinned(modules)
	if err != nil {
		return err
	}
	return executeCommand("go", append([]string{"get"}, args...), appDir)
}

func replaceNonAlphanumeric(input string, exclude ...string) string {
	var nonAlphanumericRegex *regexp.Regexp
	if len(exclude) > 0 {
		nonAlphanumericRegex = regexp.MustCompile("[^a-zA-Z0-9._" + exclude[0] + "]")
	} else {
		nonAlphanumericRegex = regexp.MustCompile("[^a-zA-Z0-9._]")
	}
	return nonAlphanumericRegex.ReplaceAllString(strings.TrimSpace(input), "-")
}
