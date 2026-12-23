#!/bin/sh
# up.sh in CI. .github/workflows/proctor.yml runs proctor run --authoritative,
# so Proctor runs the base commit's up.sh (the tested commit's with an approved
# head), copied outside the checkout, and up.sh runs this when the workflow passes GOPAMIN_CI_SUBJECT. It
# starts the instance, gopamin-01, as up.sh does locally, except that what the
# tested commit generates runs only in a sandbox: the instance's bin/gopamin runs
# bin/sandbox, which runs the build job's gopamin, or a script of the tested
# checkout's proctor/env that the cli driver or ci-sandbox.sh sends there, in a
# container with no network, a read-only root, no capabilities and the runner's
# user. The container sees the instance's folder as the host does (bin/gopamin,
# go.env, work/), but only work/ is the host's, and writable; the rest of the
# folder is the container's own; the module cache is read-only, and only
# generate-vet.sh gets a writable build cache, a volume kept for the run.
# Nothing here runs a file of the tested commit on the host: it reads only the
# go line of its go.mod.
# GOPAMIN_CI_SUBJECT names the folder that holds ci-build.sh's gopamin and
# modcache/. SANDBOX_BASE_IMAGE names the image's base by digest, which must have
# a C compiler for cgo; the Go that go.mod names, first on PATH, is copied into
# it. The binding, $PROCTOR_INSTANCE_DIR/binding.yaml, records the image's
# digests and gives the cli driver bin/sandbox as its wrapper, so every command,
# the readers included, runs in the sandbox (MODE-06). down.sh runs ci-down.sh.
set -eu
subject=${GOPAMIN_CI_SUBJECT:?GOPAMIN_CI_SUBJECT is not set}
base=${SANDBOX_BASE_IMAGE:?SANDBOX_BASE_IMAGE is not set}
checkout=${PROCTOR_CHECKOUT:?PROCTOR_CHECKOUT is not set}
home=${PROCTOR_INSTANCE_DIR:?PROCTOR_INSTANCE_DIR is not set}
instance=${PROCTOR_INSTANCE_NAME:?PROCTOR_INSTANCE_NAME is not set}
envfile=${PROCTOR_ENV_FILE:?PROCTOR_ENV_FILE is not set}
fail() {
	echo "ci-up: $*" >&2
	exit 1
}

subject=$(cd "$subject" && pwd -P)
for f in gopamin modcache; do
	[ ! -L "$subject/$f" ] || fail "$subject/$f is a symbolic link"
done
[ -f "$subject/gopamin" ] || fail "$subject has no gopamin build"
[ -d "$subject/modcache" ] || fail "$subject has no modcache folder"
home=$(cd "$home" && pwd -P)
checkout=$(cd "$checkout" && pwd -P)
umask 077

docker=$(command -v docker) || fail "docker is not on PATH"
goroot=$(cd / && GOTOOLCHAIN=local GOFLAGS='' go env GOROOT)
{ [ -f "$checkout/go.mod" ] && [ ! -L "$checkout/go.mod" ]; } || fail "$checkout/go.mod is not a regular file"
want=$(sed -n 's/^go \([0-9.]*\)$/go\1/p' "$checkout/go.mod")
have=$(cd / && GOTOOLCHAIN=local GOFLAGS='' "$goroot/bin/go" env GOVERSION)
[ "$have" = "$want" ] || fail "go.mod asks for $want but go resolved $have ($goroot)"

id=$(printf '%s' "$home" | cksum | cut -d ' ' -f 1)
tag="gopamin-sandbox:ci-$id"
label="io.github.bezmoradi.gopamin.sandbox=$id"
gocache="gopamin-sandbox-gocache-$id"
cache="$subject/modcache"
envdir="$checkout/proctor/env"
for v in "$docker" "$home" "$cache" "$envdir" "$label" "$gocache"; do
	printf '%s' "$v" | grep -qE '^[A-Za-z0-9/._:=-]+$' || fail "$v can't be written into the sandbox"
done
ctx="$home/image"
(
	umask 022
	mkdir "$ctx"
	cp "$subject/gopamin" "$ctx/gopamin"
	cp -R "$goroot" "$ctx/go"
	cat >"$ctx/enter" <<EOF
#!/bin/sh
set -eu
mkdir -p "$home/bin"
ln -s /opt/gopamin/gopamin "$home/bin/gopamin"
printf 'GOPAMIN_GOROOT=/usr/local/go\\nGOPAMIN_GOMODCACHE=%s\\n' "$cache" >"$home/go.env"
exec "\$@"
EOF
	cat >"$ctx/Dockerfile" <<EOF
FROM $base
COPY go/ /usr/local/go/
COPY --chmod=0555 gopamin enter /opt/gopamin/
ENV PATH=/usr/local/go/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
ENTRYPOINT ["/opt/gopamin/enter"]
EOF
	"$docker" build --quiet --label "$label" --tag "$tag" "$ctx" >/dev/null
)
chmod -R u+w "$ctx"
rm -rf "$ctx"
built=$("$docker" image inspect --format '{{.Id}}' "$tag")
cid=$("$docker" create --network none --label "$label" "$built")
running=$("$docker" inspect --format '{{.Image}}' "$cid")
"$docker" rm "$cid" >/dev/null
[ "$running" = "$built" ] || fail "a container of $built runs $running"
echo "ci-up: sandbox image $built: $($docker run --rm --network none --tmpfs "$home" "$built" sh -c 'go version; git --version; gcc --version | head -n 1' | tr '\n' ' ')"
"$docker" volume create --label "$label" "$gocache" >/dev/null
"$docker" run --rm --network none --user 0 --mount "type=volume,src=$gocache,dst=/gocache" --entrypoint chown "$built" "$(id -u):$(id -g)" /gocache

work="$home/work"
mkdir -p "$home/bin" "$work"
cat >"$home/bin/sandbox" <<EOF
#!/bin/sh
# sandbox PROGRAM [ARGS...] runs PROGRAM, $home/bin/gopamin
# or a script of $envdir, in the sandbox (see ci-up.sh), with
# every variable it is given but PATH, HOME and TMPDIR, plus GOPAMIN_SANDBOX=1 and
# GOSUMDB=off: the module cache was checked when the build job filled it, and
# there is no network to ask sum.golang.org again. It runs in the current folder
# when that is in work/, and otherwise in the container's own /tmp. Proctor kills
# the step's process group at its deadline, which can't reach a container, so a
# watcher in its own session removes the container once this process is gone.
program=\${1:-}
case \$program in
$home/bin/gopamin | $envdir/*) ;;
*)
	echo "sandbox: can't run '\$program': only $home/bin/gopamin and scripts of $envdir" >&2
	exit 125
	;;
esac
here=\$(pwd -P) || exit 125
case "\$here/" in
$work/*) ;;
*) here=/tmp ;;
esac
names=\$(env | sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p' | grep -vxE 'PATH|HOME|TMPDIR|PWD|OLDPWD|SHLVL|_')
set -- --env GOPAMIN_SANDBOX=1 --env GOSUMDB=off "$built" "\$@"
if [ "\$program" = "$envdir/generate-vet.sh" ]; then
	set -- --mount "type=volume,src=$gocache,dst=/tmp/gopamin-proctor/gocache" "\$@"
fi
for n in \$names; do set -- --env "\$n" "\$@"; done
name="gopamin-sandbox-\$\$-\$(od -An -N4 -tx4 /dev/urandom | tr -d ' ')"
if command -v setsid >/dev/null 2>&1; then
	setsid "$home/bin/sandbox-watch" "\$\$" "\$name" </dev/null >/dev/null 2>&1 &
fi
exec "$docker" run --rm -i --name "\$name" --label "$label" --network none --read-only \\
	--cap-drop ALL --security-opt no-new-privileges --user "$(id -u):$(id -g)" \\
	--tmpfs /tmp:rw,exec,nosuid,nodev,size=1g --env HOME=/tmp --env TMPDIR=/tmp \\
	--mount "type=tmpfs,dst=$home,tmpfs-size=268435456,tmpfs-mode=1777" --mount "type=bind,src=$work,dst=$work" \\
	--mount "type=bind,src=$cache,dst=$cache,readonly" --mount "type=bind,src=$envdir,dst=$envdir,readonly" \\
	--workdir "\$here" "\$@"
EOF
cat >"$home/bin/sandbox-watch" <<EOF
#!/bin/sh
while kill -0 "\$1" 2>/dev/null; do sleep 1; done
"$docker" rm -f "\$2"
EOF
chmod 0755 "$home/bin/sandbox" "$home/bin/sandbox-watch"
printf '#!/bin/sh\nexec %s/bin/sandbox %s/bin/gopamin "$@"\n' "$home" "$home" >"$home/bin/gopamin"
chmod 0755 "$home/bin/gopamin"
printf 'GOPAMIN_GOROOT=%s\nGOPAMIN_GOMODCACHE=%s\n' "$goroot" "$cache" >"$home/go.env"
version=$(cd "$work" && "$home/bin/gopamin" version) || fail "the sandboxed gopamin doesn't run"
echo "ci-up: the sandbox runs $version"
printf 'GOPAMIN_PROCTOR_HOME=%s\n' "$home" >>"$envfile"
cat >"$home/binding.yaml" <<YAML
environment: $instance
drivers:
  cli:
    GOPAMIN_PROCTOR_HOME_env: GOPAMIN_PROCTOR_HOME
    wrapper: ["$home/bin/sandbox"]
image: { built_digest: "$built", running_digest: "$running" }
YAML
echo "ci-up: $instance in $home"
