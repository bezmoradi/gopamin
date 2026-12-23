# Installation

```sh
curl -fsSL https://github.com/bezmoradi/gopamin/releases/latest/download/install.sh | sh
```

The script:

- runs on linux and darwin, amd64 and arm64, and stops with one line on anything else, or when `curl`, `tar`, `git`, `sha256sum` or `shasum`, or a Go that can create projects is missing (see [Requirements](#requirements));
- downloads the release's archive for your platform, checks it against the SHA-256 written into the script and against the archive's own `SHA256SUMS`, and checks that its `gopamin version` prints the release's version;
- installs `gopamin` into `~/.local/bin` without sudo, and prints the `export PATH=...` line to add to `~/.bashrc` or `~/.zshrc` if that folder isn't on your `PATH`;
- changes nothing in the folder when a download or check fails.

Then check that it runs:

```sh
gopamin version
```

`latest` is the newest published release that isn't a prerelease; `releases/download/v<version>/install.sh` installs that version, such as `releases/download/v1.4.0/install.sh`.

## Install somewhere else

Set `GOPAMIN_INSTALL_DIR` to the folder to install into:

```sh
curl -fsSL https://github.com/bezmoradi/gopamin/releases/latest/download/install.sh | GOPAMIN_INSTALL_DIR="$HOME/bin" sh
```

## Update

Run the install command again. `gopamin new` asks GitHub for the latest release and, when it is newer than yours, prints the command that updates the `gopamin` in the folder it runs from before it creates the project:

```text
Gopamin v1.5.0 is available (you have v1.4.0). To update:
  curl -fsSL https://github.com/bezmoradi/gopamin/releases/latest/download/install.sh | GOPAMIN_INSTALL_DIR='/home/you/.local/bin' sh
Or, with Go: go install github.com/bezmoradi/gopamin@v1.5.0
Set GOPAMIN_NO_UPDATE_CHECK=1 to stop this check.
```

The check asks `https://api.github.com/repos/bezmoradi/gopamin/releases/latest`, sending only `gopamin/<version>` as the User-Agent. It never blocks: it gives up silently after 3 seconds or on any error. Other commands (`version`, `help`, completion) don't run it. Set `GOPAMIN_NO_UPDATE_CHECK=1` to turn it off; it is also off when `CI` or `GITHUB_ACTIONS` is set.

## Check the script first

To check the script before it runs, download it and verify that the release workflow built it, with a signed-in [GitHub CLI](https://cli.github.com):

```sh
curl -fsSLO https://github.com/bezmoradi/gopamin/releases/latest/download/install.sh
gh attestation verify install.sh -R bezmoradi/gopamin --signer-workflow bezmoradi/gopamin/.github/workflows/release.yml
sh install.sh
```

Each release's notes show how to check an archive the same way.

## Requirements

`gopamin new` runs `git init`, `go mod init`, `go get` and `go mod tidy` in the project it creates, so the script refuses to install without them:

- **Go** 1.27.5 or later, the version the generated `go.mod` files name. Go 1.21 or later also works when `go env GOTOOLCHAIN` is `auto` (the default) or `<name>+auto`: Go then downloads Go 1.27.5 the first time Gopamin creates a project, and the script prints a note saying so. With `GOTOOLCHAIN` set to `local`, `path`, `<name>+path` or a bare `<name>` such as `go1.26.0`, Go can't download, so it must be 1.27.5 or later. Downloads are at [go.dev/dl](https://go.dev/dl).
- **Git**, because every project starts as a Git repository.

The projects themselves use two more tools:

- **Docker**, for a project with a containerized database, a broker or OpenTelemetry: `make dev` starts them from the project's `docker-compose.yml`, and every type but hello-world ships a `Dockerfile`.
- **GNU Make**, for the targets in each project's `Makefile`, such as `make dev`, `make run`, `make check` and `make arch-check`. Without it, run the commands the `Makefile` lists yourself.
