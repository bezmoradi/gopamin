package commands

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"
)

const latestURL = "https://api.github.com/repos/bezmoradi/gopamin/releases/latest"

const installScript = "https://github.com/bezmoradi/gopamin/releases/latest/download/install.sh"

const updateWait = 3 * time.Second

func updateHint(latest string) string {
	return fmt.Sprintf("\nGopamin %v is available (you have %v). To update:\n  curl -fsSL %v | %vsh\nOr, with Go: go install github.com/bezmoradi/gopamin@%v\nSet GOPAMIN_NO_UPDATE_CHECK=1 to stop this check.\n\n",
		latest, VERSION, installScript, installDirPrefix(), latest)
}

func installDirPrefix() string {
	exe, err := os.Executable()
	if err != nil {
		return ""
	}
	exe, err = filepath.EvalSymlinks(exe)
	if err != nil {
		return ""
	}
	dir := filepath.Dir(exe)
	if !filepath.IsAbs(dir) || strings.IndexFunc(dir, unsafeRune) >= 0 || !utf8.ValidString(dir) {
		return ""
	}
	return "GOPAMIN_INSTALL_DIR='" + strings.ReplaceAll(dir, "'", `'\''`) + "' "
}

func unsafeRune(r rune) bool {
	return unicode.IsControl(r) || unicode.Is(unicode.Cf, r) || unicode.Is(unicode.Zl, r) || unicode.Is(unicode.Zp, r)
}

func newerVersion() string {
	for _, env := range []string{"GOPAMIN_NO_UPDATE_CHECK", "CI", "GITHUB_ACTIONS"} {
		if os.Getenv(env) != "" {
			return ""
		}
	}

	ctx, cancel := context.WithTimeout(context.Background(), updateWait)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, latestURL, nil)
	if err != nil {
		return ""
	}
	req.Header.Set("Accept", "application/vnd.github+json")
	req.Header.Set("User-Agent", "gopamin/"+VERSION)
	client := http.Client{Timeout: updateWait}
	res, err := client.Do(req)
	if err != nil {
		return ""
	}
	defer func() { _ = res.Body.Close() }()
	if res.StatusCode != http.StatusOK {
		return ""
	}

	var info struct {
		TagName    string `json:"tag_name"`
		Draft      bool   `json:"draft"`
		Prerelease bool   `json:"prerelease"`
	}
	if err := json.NewDecoder(io.LimitReader(res.Body, 1<<20)).Decode(&info); err != nil || info.Draft || info.Prerelease {
		return ""
	}
	if !strings.HasPrefix(info.TagName, "v") || !isNewer(info.TagName, VERSION) {
		return ""
	}
	return info.TagName
}

func isNewer(a, b string) bool {
	versionA, okA := parseVersion(a)
	versionB, okB := parseVersion(b)
	return okA && okB && slices.Compare(versionA, versionB) > 0
}

func parseVersion(version string) ([]int, bool) {
	parts := strings.Split(strings.TrimPrefix(version, "v"), ".")
	if len(parts) != 3 {
		return nil, false
	}
	numbers := make([]int, 3)
	for i, part := range parts {
		if part == "" || strings.Trim(part, "0123456789") != "" {
			return nil, false
		}
		n, err := strconv.Atoi(part)
		if err != nil {
			return nil, false
		}
		numbers[i] = n
	}
	return numbers, true
}
