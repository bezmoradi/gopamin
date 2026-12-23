package scaffolder

import (
	"bytes"
	"fmt"
	"go/format"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"text/template"
	"time"

	"github.com/bezmoradi/gopamin/internal/templates"
	"github.com/fatih/color"
)

var outsideModulePath = regexp.MustCompile("[^a-zA-Z0-9._/]")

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

	var adminPassword, demoPassword string
	if p.HasAuth() {
		adminPassword, demoPassword = randomToken(16), randomToken(16)
		p.Secrets.JWTSecret = randomToken(32)
		if p.Secrets.AdminPasswordHash, err = hashPassword(adminPassword); err != nil {
			abort(t, err)
		}
		if p.Secrets.DemoPasswordHash, err = hashPassword(demoPassword); err != nil {
			abort(t, err)
		}
	}

	if err := generate(&p, !t.hasGit); err != nil {
		abort(t, err)
	}

	if err := goModTidy(p.Path); err != nil {
		abort(t, fmt.Errorf("go mod tidy failed: %w", err))
	}

	fmt.Printf("%v "+buildSuccessMessage+"\n", p.Name)
	if p.HasAuth() {
		color.Cyan("Demo login for POST /login: username \"admin\", password %q.", adminPassword)
		color.Cyan("A second user, to see that each one reaches only its own data: username \"demo\", password %q.", demoPassword)
		color.Cyan("This is the only time the passwords are shown; .env keeps only their hashes. Run `make hash-password` to set a new one.")
	}
}

func abort(t target, cause error) {
	fmt.Printf("Error generating project: %v\n", cause)
	if err := t.remove(); err != nil {
		fmt.Printf("Error removing the partial project in %q: %v\n", t.path, err)
	}
	os.Exit(1)
}

func generate(p *Project, gitInit bool) error {
	if err := initGoMod(p.Name, p.Path); err != nil {
		return err
	}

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

func HasVendorElement(name string) bool {
	return slices.Contains(strings.Split(ModulePath(name), "/"), "vendor")
}

func ModulePath(name string) string {
	return outsideModulePath.ReplaceAllString(strings.TrimSpace(name), "-")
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
	args, err := pinned(modules)
	if err != nil {
		return err
	}
	return executeCommand("go", append([]string{"get"}, args...), appDir)
}
