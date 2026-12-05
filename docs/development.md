# Development

This page is for working on Gopamin itself. [CLAUDE.md](../CLAUDE.md) holds the design, the recipe tables and the conventions.

## Build from source

With Go 1.27.3 or later, in Gopamin's checkout:

```sh
go build -o gopamin github.com/bezmoradi/gopamin
```

## Check a change

```sh
go build ./... && go vet ./... && go test ./... && test -z "$(gofmt -l .)"
```

`go test ./...` renders every template and parses the Go and YAML it produces, without generating a project. A change to the templates or the scaffolder also needs real projects generated and checked: [CLAUDE.md](../CLAUDE.md#testing) lists which checks and shapes.

The [Proctor](https://github.com/bezmoradi/proctor) suite in `proctor/` specifies the CLI and the projects it generates. With `proctor` on `PATH` and the network on, from the repository root:

```sh
sh proctor/env/run.sh
```

CI runs the same suite on every pull request to `main`; [CLAUDE.md](../CLAUDE.md#proctor) explains writing scenarios and the CI jobs.

## Build a release locally

```sh
scripts/release.sh <version> <dir>
```

From a clean checkout, with `<version>` equal to `VERSION` in `internal/commands/constants.go` without its `v`, it writes the four archives (linux and darwin, amd64 and arm64), the third-party notices, `install.sh` and `SHA256SUMS` into `<dir>`.

## Releasing

Only the owner (`bezmoradi`) can release: `.github/workflows/release.yml` refuses a tag pushed by anyone else, one not on `main`, one that doesn't equal `VERSION`, and a commit whose Proctor run on `main` didn't pass.

1. Set `VERSION` in `internal/commands/constants.go` to the new version (`vX.Y.Z`), and the version the `gopamin version` scenarios in `proctor/specs/basics.yaml` and `proctor/specs/edges.yaml` expect, and merge that to `main`.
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
