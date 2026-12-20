#!/bin/sh
# Starts one instance: its own copy of the gopamin prepare built, an empty work
# folder the scenarios generate projects in, and the binding Proctor reads. In CI
# (GOPAMIN_CI_SUBJECT set) ci-up.sh starts it instead.
set -eu
if [ -n "${GOPAMIN_CI_SUBJECT:-}" ]; then
	exec sh proctor/env/ci-up.sh
fi
# shellcheck source=proctor/env/common.sh
. proctor/env/common.sh
home=${PROCTOR_INSTANCE_DIR:?PROCTOR_INSTANCE_DIR is not set}
instance=${PROCTOR_INSTANCE_NAME:?PROCTOR_INSTANCE_NAME is not set}
if [ ! -x "$shared/bin/gopamin" ] || [ ! -f "$shared/go.env" ]; then
	echo "up: $shared has no gopamin build; run proctor/env/prepare.sh first" >&2
	exit 1
fi
mkdir -p "$home/bin" "$home/work"
cp "$shared/bin/gopamin" "$home/bin/gopamin"
cp "$shared/go.env" "$home/go.env"
printf 'GOPAMIN_PROCTOR_HOME=%s\n' "$home" >>"${PROCTOR_ENV_FILE:?PROCTOR_ENV_FILE is not set}"
cat >"$home/binding.yaml" <<YAML
environment: $instance
drivers:
  cli:
    GOPAMIN_PROCTOR_HOME_env: GOPAMIN_PROCTOR_HOME
YAML
version=$("$home/bin/gopamin" version)
echo "up: $version in $home"
