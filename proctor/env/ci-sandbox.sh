#!/bin/sh
if [ -z "${GOPAMIN_SANDBOX:-}" ] && [ -x "${GOPAMIN_PROCTOR_HOME:?GOPAMIN_PROCTOR_HOME is not set; see proctor/env/up.sh}/bin/sandbox" ]; then
	exec "$GOPAMIN_PROCTOR_HOME/bin/sandbox" "$(cd "$(dirname "$0")" && pwd -P)/$(basename "$0")" "$@"
fi
