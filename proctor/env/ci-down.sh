#!/bin/sh
# down.sh in CI, where up.sh ran ci-up.sh: removes any sandbox container still
# running, the build cache volume, the sandbox image and what ci-up.sh made in
# the instance's folder.
set -eu
home=${PROCTOR_INSTANCE_DIR:?PROCTOR_INSTANCE_DIR is not set}
[ -d "$home" ] || exit 0
home=$(cd "$home" && pwd -P)
id=$(printf '%s' "$home" | cksum | cut -d ' ' -f 1)
label="io.github.bezmoradi.gopamin.sandbox=$id"
for c in $(docker ps -aq --filter "label=$label"); do
	docker rm -f "$c" >/dev/null
done
docker volume rm "gopamin-sandbox-gocache-$id" >/dev/null 2>&1 || true
docker image rm "gopamin-sandbox:ci-$id" >/dev/null 2>&1 || true
chmod -R u+w "$home"
rm -rf "${home:?}/bin" "${home:?}/work" "${home:?}/go.env" "${home:?}/binding.yaml" "${home:?}/image"
echo "ci-down: removed the sandbox of $home"
