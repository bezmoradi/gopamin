# Development

This page is for working on Gopamin itself. [AGENTS.md](../AGENTS.md) holds the conventions and says where the rules for each folder are.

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
| Known vulnerabilities, also in the eight generated projects | `sh scripts/check-go.sh vulnerabilities` |
| Imports between packages | `sh scripts/check-arch.sh` |
| Eight generated projects, each with `make check` | `sh scripts/check-generated.sh` |
| Release archives | `sh scripts/rehearse-release.sh` |
| The Proctor suite | `sh proctor/env/run.sh` |
| The Proctor suite as the pipeline runs it, on Linux | `sh proctor/env/rehearse.sh` |

There are no unit tests. After a change to the templates or the scaffolder, also generate the shapes it reaches: [internal/AGENTS.md](../internal/AGENTS.md#checking-a-change-here) says which checks and shapes, and [proctor/AGENTS.md](../proctor/AGENTS.md#writing-scenarios) how to write scenarios.

The files `.typos.toml`, `.gitleaks.toml` and `.markdownlint-cli2.jsonc` hold the linters' settings. The scripts make each linter read only its own file, so a settings or ignore file elsewhere changes nothing. Allow a false alarm there, by its exact value and path; `typos` can match only a file name. If the secret scan finds a real secret, revoke it first, and don't write it in an issue or a pull request.

CI runs these checks on every pull request, on every push to `main`, every Monday at 06:17 UTC and when someone starts it by hand. On Mondays it meets what changed outside this repository: new vulnerabilities, and new versions of the modules that generated projects install.

## The suite here and in the pipeline

`sh proctor/env/run.sh` runs gopamin directly on your machine, which is quick. The pipeline runs it in a sandbox. Before you push a change to `proctor/`, to a template or to the scaffolder, also run the suite the pipeline's way:

```sh
sh proctor/env/rehearse.sh
```

It does what the `build` and `verify` jobs of `proctor.yml` do, with the same scripts and the same image: it fills an empty module cache, builds the sandbox and runs `proctor run --authoritative --rehearse` on the commit you have checked out. It takes several minutes and needs Linux, Docker, the network, an up-to-date `origin/main` and no uncommitted changes. `verify.sh` doesn't run it. Arguments go to Proctor. When the commit changes `proctor/`, add the approval that the owner's `review-override` label gives in the pipeline:

```sh
sh proctor/env/rehearse.sh --approved-head "$(git rev-parse HEAD)"
```

It refuses to run on a Mac, because the sandbox image gets this machine's own Go and gopamin, and a Mac's don't run in a Linux container.

These differences between the two runs remain:

| `run.sh` | Pipeline and `rehearse.sh` | What can go wrong |
| --- | --- | --- |
| The machine's `sh`, `awk`, `sed`, `find`, `perl`, Git and C compiler | Those of the pinned Ubuntu image | A script that needs one system's tool. Keep `proctor/env/` to POSIX `sh` and `awk` |
| A file system that may ignore case, as on a Mac | One that doesn't | A wrong case in a path passes on the Mac. Use lower-case ids ([proctor/AGENTS.md](../proctor/AGENTS.md#writing-scenarios)) |
| Reaches the network, though Go doesn't: `GOPROXY=off` | Loopback only | A command that quietly needs the network |
| A module cache that every checkout shares and that keeps old modules | An empty one, filled from `shapes.txt` alone | A scenario whose shape isn't in `shapes.txt` passes here |
| Build caches that stay | `generate-start` compiles from nothing each time | A step that is quick here comes near its time limit there. Every command gets 180 s |
| Commands start at once | Each command starts a container, often on a slower machine | A claim about time. `sh scripts/lint.sh measured` refuses those |
| A user who can write anywhere they may | A read-only system, where only `work/`, the temporary folder and the instance's folder are writable | A command that writes elsewhere |
| `TMPDIR` as you set it | `/tmp` | A claim on text that holds the path: never make one |
| The files as they are, with their own environment scripts | A commit, with the base commit's environment scripts until the owner approves the head | A file you forgot to commit, or a changed environment script that isn't used yet |

`HOME` isn't on the list: each local instance gets an empty one, so your Git identity and Go settings don't reach the suite. Only GitHub can check the job's identity, `CODEOWNERS` and the verdict.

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

A patch release holds no breaking change: the release workflow refuses it when a pull request since `vX.Y.0` is labelled `breaking` or has neither label. Correct a wrong label and run the job again, or release a new minor or major version.

## Comments

No file here carries a comment or a lint suppression, apart from the few lines [AGENTS.md](../AGENTS.md#conventions) names. One command checks it, and so do CI and the `pre-commit` hook:

```sh
go run ./internal/nocomments
```

It reads every file Git tracks and every new one Git doesn't ignore, each with a tokenizer for its language, and prints `file:line` for each comment. A template is read as the file it generates, which `internal/templates/main.go` names, with its actions taken out. The check also reads the shell in a workflow's `run:`, a Makefile recipe, a Dockerfile's `RUN` and a script written by a here-document. Any other string is data, so it doesn't see a comment inside an awk, jq or perl program in quotes: keep those free of comments by hand. A file type it doesn't know fails the check; add it to `internal/nocomments/languages.go`.

## Claude review

Claude reviews a pull request when the owner (`bezmoradi`) asks for it, in a new comment that starts with:

```text
@claude review
```

Add what it should look at after those words. It reviews the latest commit, and its report arrives as a comment.

Asking blocks the merge at once: the job `Claude review block` posts a GitHub review that requests changes, before Claude starts. The merge opens again when

- the review ends with `Verdict: pass` and the commit it reviewed is still the pull request's latest, or
- the owner dismisses the block by hand.

After `Verdict: block`, `Verdict: unsure` or a review that failed, the merge stays blocked. Fix what the report names, push, and ask again: the new request brings a block of its own and dismisses the older one. A push after a `pass` isn't blocked until the owner asks again.

Nothing else starts it: no push, no label, no edited comment, no comment on an issue, and nobody else's comment. A pull request from a fork isn't reviewed, because the review runs the branch's code.

Without a review nothing is blocked: a pull request that never had one can merge.

The workflow is `.github/workflows/claude-code-review.yml`, and what Claude looks for is in `.github/claude-review.md`. Both are read from `main`, so a change to them works only once it is there. Claude runs the branch's code in Claude Code's sandbox, with a token that can only read. That job saves and restores no cache.

## The zizmor exception

One zizmor warning, `dangerous-triggers`, is switched off for two files, in `.github/zizmor.yml`. It warns about a workflow's trigger, whatever the workflow does with it:

- `claude-code-review.yml` needs `issue_comment`, so that a comment can start a review. That is dangerous when anyone's comment can start a run. Here only the owner's can, a fork's pull request is refused before its code is checked out, and the job that runs a branch's code has a token that can only read.
- `workflow-guard.yml` needs `pull_request_target`, so that a pull request can't edit the guard that judges it. That is dangerous when a workflow runs the pull request's code. The guard runs none: it reads the list of changed files and the labels.

The warning stays on for every other file.

## Reusing a pull request's verdict

A pull request must be up to date with `main` and is squashed, so the commit on `main` usually has exactly the files its last Proctor run tested. The Proctor workflow then skips the second run. On a push to `main`, its `reuse` job runs `scripts/reuse-pr-verdict.sh`, which says yes only when the pull request's run passed and its signed attestation, made by `proctor.yml` in this repository, names the same Git tree as the pushed commit. Any doubt, a missing attestation or a failure of the job itself means the full suite runs. The verdict job names the run it reused.

## Dependencies

Dependabot (`.github/dependabot.yml`) proposes updates every three months, on the first day of January, April, July and October, for the workflows' actions, which are pinned to full commit SHAs, and for Gopamin's own Go modules, each in one grouped pull request, after a version has been out for seven days. It can't see the versions Gopamin writes into generated projects, or the CI sandbox image, so those are raised by hand: `modulePins` and `securityFloor` in `internal/scaffolder/versions.go`, the tool versions in `makefile.tmpl`, the images in `docker-compose.tmpl` and the Dockerfile template, the action commits in `github-ci.tmpl`, the linters in `scripts/lint.sh`, `scripts/check-go.sh`'s govulncheck, and `SANDBOX_BASE_IMAGE` in `proctor.yml`.

A new version, also one that fixes a security problem, can wait up to three months for its pull request, so make an urgent update by hand. A Dependabot pull request that changes `.github/` still needs the owner's `review-override` label.

## Build a release locally

```sh
scripts/release.sh <version> <dir>
```

From a clean checkout, with `<version>` equal to `VERSION` in `internal/commands/constants.go` without its `v`, it writes the four archives (linux and darwin, amd64 and arm64), the third-party notices, `install.sh` and `SHA256SUMS` into `<dir>`. `scripts/check-release.sh <version> <dir>` checks them, and `sh scripts/rehearse-release.sh` does both in a temporary folder, as CI does.

## Releasing

Only the owner (`bezmoradi`) can release: `.github/workflows/release.yml` refuses a tag pushed by anyone else, one not on `main`, one that doesn't equal `VERSION`, a commit whose CI and Proctor runs on `main` didn't both pass, and a [patch release with a breaking change](#breaking-or-not). A Proctor run that [reused a pull request's verdict](#reusing-a-pull-requests-verdict) counts as passed.

1. Set `VERSION` in `internal/commands/constants.go` to the new version (`vX.Y.Z`, without extra zeros such as `v1.07.0`), and merge that to `main`. The Proctor scenarios check only the version's format, so the bump changes nothing in `proctor/`.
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
