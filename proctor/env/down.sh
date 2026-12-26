#!/bin/sh
set -eu
if [ -n "${GOPAMIN_CI_SUBJECT:-}" ]; then
	exec sh proctor/env/ci-down.sh
fi
home=${PROCTOR_INSTANCE_DIR:?PROCTOR_INSTANCE_DIR is not set}
rm -rf "${home:?}/bin" "${home:?}/work" "${home:?}/home" "${home:?}/go.env" "${home:?}/binding.yaml"
