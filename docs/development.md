# Development

This page is for working on Gopamin itself. [CLAUDE.md](../CLAUDE.md) holds the design, the recipe tables and the conventions.

## Build from source

With Go 1.27.5 or later, in Gopamin's checkout:

```sh
go build -o gopamin github.com/bezmoradi/gopamin
```

## Check a change

```sh
go build ./... && go vet ./... && go test ./... && test -z "$(gofmt -l .)"
go run "github.com/golangci/golangci-lint/v2/cmd/golangci-lint@$(sed -n 's/^GOLANGCI_LINT_VERSION := //p' internal/templates/common/files/makefile.tmpl)" run ./...
```

`go test ./...` renders every template and parses the Go and YAML it produces, without generating a project. A change to the templates or the scaffolder also needs real projects generated and checked: [CLAUDE.md](../CLAUDE.md#testing) lists which checks and shapes. On every pull request, the Checks workflow (`.github/workflows/checks.yml`) runs these commands (the root `.golangci.yml` holds the linters a generated project runs, `modernize` included) and `make check` in eight generated projects.

The [Proctor](https://github.com/bezmoradi/proctor) suite in `proctor/` specifies the CLI and the projects it generates. With `proctor` on `PATH` and the network on, from the repository root:

```sh
sh proctor/env/run.sh
```

CI runs the same suite on every pull request to `main`; [CLAUDE.md](../CLAUDE.md#proctor) explains writing scenarios and the CI jobs.

## Comments

No file here carries a comment or a lint suppression, apart from the few lines [CLAUDE.md](../CLAUDE.md#conventions) names. One command checks it:

```sh
go run ./internal/nocomments
```

The Comments workflow runs it on every pull request and every push to `main`. To run it before each commit too, turn on the repository's Git hook once per clone:

```sh
git config core.hooksPath .githooks
```

It reads every file Git tracks and every new one Git doesn't ignore, each with a tokenizer for its language, and prints `file:line` for each comment. A template is read as the file it generates, which `internal/templates/main.go` names, with its actions taken out. The check also reads the shell in a workflow's `run:`, a Makefile recipe, a Dockerfile's `RUN` and a script written by a here-document. Any other string is data, so it doesn't see a comment inside an awk, jq or perl program in quotes: keep those free of comments by hand. A file type it doesn't know fails the check; add it to `internal/nocomments/languages.go`.

The scripts are clean under `shellcheck -x -P SCRIPTDIR -S warning proctor/env/*.sh scripts/*.sh`.

## Reusing a pull request's verdict

A pull request must be up to date with `main` and is squashed, so the commit on `main` usually has exactly the files its last Proctor run tested. The Proctor workflow then skips the second run. On a push to `main`, its `reuse` job runs `scripts/reuse-pr-verdict.sh`, which says yes only when the pull request's run passed and its signed attestation, made by `proctor.yml` in this repository, names the same Git tree as the pushed commit. Any doubt, a missing attestation or a failure of the job itself means the full suite runs. The verdict job names the run it reused.

## Dependencies

Dependabot (`.github/dependabot.yml`) proposes updates once a week for the workflows' actions, which are pinned to full commit SHAs, and for Gopamin's own Go modules, each in one grouped pull request, after a version has been out for seven days. It can't see the versions Gopamin writes into generated projects, or the CI sandbox image, so those are raised by hand: `modulePins` and `securityFloor` in `internal/scaffolder/versions.go`, the tool versions in `makefile.tmpl`, the images in `docker-compose.tmpl` and the Dockerfile template, and `SANDBOX_BASE_IMAGE` in `proctor.yml`.

A Dependabot pull request that changes `.github/` still needs the owner's `review-override` label. Its workflows read Dependabot's secrets, not the Actions ones, so the `claude-review` check needs `CLAUDE_CODE_OAUTH_TOKEN` there too (Settings, Secrets and variables, Dependabot).

## Build a release locally

```sh
scripts/release.sh <version> <dir>
```

From a clean checkout, with `<version>` equal to `VERSION` in `internal/commands/constants.go` without its `v`, it writes the four archives (linux and darwin, amd64 and arm64), the third-party notices, `install.sh` and `SHA256SUMS` into `<dir>`.

## Releasing

Only the owner (`bezmoradi`) can release: `.github/workflows/release.yml` refuses a tag pushed by anyone else, one not on `main`, one that doesn't equal `VERSION`, and a commit whose Proctor run on `main` didn't pass. A run that [reused a pull request's verdict](#reusing-a-pull-requests-verdict) counts as passed.

1. Set `VERSION` in `internal/commands/constants.go` to the new version (`vX.Y.Z`), and merge that to `main`. The Proctor scenarios check only the version's format, so the bump changes nothing in `proctor/`.
2. Tag `main` and push the tag:

   ```sh
   git fetch origin && git tag -a vX.Y.Z -m "Gopamin X.Y.Z" origin/main && git push origin vX.Y.Z
   ```

3. Watch the release workflow:

   ```sh
   gh run watch "$(gh run list --workflow release.yml --limit 1 --json databaseId --jq '.[0].databaseId')"
   ```

4. Check the draft with `gh release view vX.Y.Z`: it lists the four archives, the NOTICES file, `install.sh` and `SHA256SUMS`.
5. Publish it with `gh release edit vX.Y.Z --draft=false`, or on the releases page. From then on the install command installs it, and older versions announce it.

Don't move a pushed tag: Go's checksum database keeps the first contents it saw for a version, so `go install` of a moved tag fails its checksum check. Fix a failed release with a new patch version.
