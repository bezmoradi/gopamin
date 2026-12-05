#!/bin/sh
# Removes what up.sh made in the instance's folder, generated projects included.
# In CI (GOPAMIN_CI_SUBJECT set) ci-down.sh removes what ci-up.sh made.
set -eu
if [ -n "${GOPAMIN_CI_SUBJECT:-}" ]; then
	exec sh proctor/env/ci-down.sh
fi
home=${PROCTOR_INSTANCE_DIR:?PROCTOR_INSTANCE_DIR is not set}
rm -rf "${home:?}/bin" "${home:?}/work" "${home:?}/go.env" "${home:?}/binding.yaml"
