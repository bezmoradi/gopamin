# Development

This page is for working on Gopamin itself. [CLAUDE.md](../CLAUDE.md) holds the design, the recipe tables and the conventions.

## Build from source

With Go 1.27.5 or later, in Gopamin's checkout:

```sh
go build -o gopamin github.com/bezmoradi/gopamin
```

## Every check on your machine

```sh
sh scripts/verify.sh
```

It runs every check that a machine can, with the same scripts as CI, and goes on after a failure. Each check ends as `PASS`, `FAIL` or `NOT RUN`, and the last two come with the command that repeats it. The exit code is 0 only when every check ran and passed. It needs Go, GNU Make, Git, curl and the network, Docker for the linters that run in containers, and a [Proctor](https://github.com/bezmoradi/proctor) of the series in `proctor/proctor.yaml` on `PATH` for the suite.

| Check | Command |
| --- | --- |
| One static check | `sh scripts/lint.sh NAME`; without a name it lists them |
| Build, vet, gofmt, `go mod tidy` and `go fix` | `sh scripts/check-go.sh modules` |
| Builds for every release platform | `sh scripts/check-go.sh cross` |
| Known vulnerabilities | `sh scripts/check-go.sh vulnerabilities` |
| Imports between packages | `sh scripts/check-arch.sh` |
| Eight generated projects, each with `make check` | `sh scripts/check-generated.sh` |
| Release archives | `sh scripts/rehearse-release.sh` |
| The Proctor suite | `sh proctor/env/run.sh` |

There are no unit tests. After a change to the templates or the scaffolder, also generate the shapes it reaches: [CLAUDE.md](../CLAUDE.md#testing) says which checks and shapes, and [how to write scenarios](../CLAUDE.md#proctor).

The files `.typos.toml`, `.gitleaks.toml` and `.markdownlint-cli2.jsonc` hold the linters' settings. Allow a false alarm there, by its exact value and path. If the secret scan finds a real secret, revoke it first, and don't write it in an issue or a pull request.

CI runs these checks on every pull request, on every push to `main`, every Monday at 06:17 UTC and when someone starts it by hand. On Mondays it meets what changed outside this repository: new vulnerabilities, and new versions of the modules that generated projects install.

## Git hooks

Turn them on once per clone:

```sh
git config core.hooksPath .githooks
```

- `pre-commit` refuses a commit whose staged files hold a comment.
- `pre-push` builds and runs gopamin at each pushed commit, on a Mac only, because no GitHub job runs on one.

## Breaking or not

Every pull request carries exactly one of the labels `breaking` and `not-breaking`. It is breaking when a user must act after updating gopamin:

- a flag or a value of a flag is gone, renamed or means something else
- a default changed, so the same command creates a different kind of project
- a generated file or `make` target that people or scripts rely on moved or is gone

Projects that already exist never change, so a fix or an addition in new projects isn't breaking. A Dependabot pull request without a label counts as not breaking.

## Comments

No file here carries a comment or a lint suppression, apart from the few lines [CLAUDE.md](../CLAUDE.md#conventions) names. One command checks it, and so do CI and the `pre-commit` hook:

```sh
go run ./internal/nocomments
```

It reads every file Git tracks and every new one Git doesn't ignore, each with a tokenizer for its language, and prints `file:line` for each comment. A template is read as the file it generates, which `internal/templates/main.go` names, with its actions taken out. The check also reads the shell in a workflow's `run:`, a Makefile recipe, a Dockerfile's `RUN` and a script written by a here-document. Any other string is data, so it doesn't see a comment inside an awk, jq or perl program in quotes: keep those free of comments by hand. A file type it doesn't know fails the check; add it to `internal/nocomments/languages.go`.

## Reusing a pull request's verdict

A pull request must be up to date with `main` and is squashed, so the commit on `main` usually has exactly the files its last Proctor run tested. The Proctor workflow then skips the second run. On a push to `main`, its `reuse` job runs `scripts/reuse-pr-verdict.sh`, which says yes only when the pull request's run passed and its signed attestation, made by `proctor.yml` in this repository, names the same Git tree as the pushed commit. Any doubt, a missing attestation or a failure of the job itself means the full suite runs. The verdict job names the run it reused.

## Dependencies

Dependabot (`.github/dependabot.yml`) proposes updates once a week for the workflows' actions, which are pinned to full commit SHAs, and for Gopamin's own Go modules, each in one grouped pull request, after a version has been out for seven days. It can't see the versions Gopamin writes into generated projects, or the CI sandbox image, so those are raised by hand: `modulePins` and `securityFloor` in `internal/scaffolder/versions.go`, the tool versions in `makefile.tmpl`, the images in `docker-compose.tmpl` and the Dockerfile template, the action commits in `github-ci.tmpl`, the linters in `scripts/lint.sh`, `scripts/check-go.sh`'s govulncheck, and `SANDBOX_BASE_IMAGE` in `proctor.yml`.

A Dependabot pull request that changes `.github/` still needs the owner's `review-override` label. Its workflows read Dependabot's secrets, not the Actions ones, so the `claude-review` check needs `CLAUDE_CODE_OAUTH_TOKEN` there too (Settings, Secrets and variables, Dependabot).

## Build a release locally

```sh
scripts/release.sh <version> <dir>
```

From a clean checkout, with `<version>` equal to `VERSION` in `internal/commands/constants.go` without its `v`, it writes the four archives (linux and darwin, amd64 and arm64), the third-party notices, `install.sh` and `SHA256SUMS` into `<dir>`. `scripts/check-release.sh <version> <dir>` checks them, and `sh scripts/rehearse-release.sh` does both in a temporary folder, as CI does.

## Releasing

Only the owner (`bezmoradi`) can release: `.github/workflows/release.yml` refuses a tag pushed by anyone else, one not on `main`, one that doesn't equal `VERSION`, and a commit whose CI and Proctor runs on `main` didn't both pass. A Proctor run that [reused a pull request's verdict](#reusing-a-pull-requests-verdict) counts as passed.

1. Set `VERSION` in `internal/commands/constants.go` to the new version (`vX.Y.Z`), and merge that to `main`. The Proctor scenarios check only the version's format, so the bump changes nothing in `proctor/`.
2. Tag `main` and push the tag:

   ```sh
   git fetch origin && git tag -a vX.Y.Z -m "Gopamin X.Y.Z" origin/main && git push origin vX.Y.Z
   ```

3. Watch the release workflow, which first waits for CI and Proctor on that commit:

   ```sh
   gh run watch "$(gh run list --workflow release.yml --limit 1 --json databaseId --jq '.[0].databaseId')"
   ```

4. Check the draft with `gh release view vX.Y.Z`: it lists the four archives, the NOTICES file, `install.sh` and `SHA256SUMS`.
5. Publish it with `gh release edit vX.Y.Z --draft=false`, or on the releases page. From then on the install command installs it, and older versions announce it.

Don't move a pushed tag: Go's checksum database keeps the first contents it saw for a version, so `go install` of a moved tag fails its checksum check. Fix a failed release with a new patch version.
