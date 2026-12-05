# shellcheck shell=sh
# Sourced first by a script of proctor/env that must run beside the tested gopamin
# rather than on the host: one that needs gopamin's network or files (a local
# listener, a module cache of its own), or that compiles what gopamin generated
# (generate-vet.sh). Locally it does nothing. In CI, where ci-up.sh gives the
# instance bin/sandbox, it runs the whole script again in the sandbox, where the
# instance's folder has the same layout ($GOPAMIN_PROCTOR_HOME/bin/gopamin,
# go.env, work/) and the script's temporary files under it stay in the container.
if [ -z "${GOPAMIN_SANDBOX:-}" ] && [ -x "${GOPAMIN_PROCTOR_HOME:?GOPAMIN_PROCTOR_HOME is not set; see proctor/env/up.sh}/bin/sandbox" ]; then
	exec "$GOPAMIN_PROCTOR_HOME/bin/sandbox" "$(cd "$(dirname "$0")" && pwd -P)/$(basename "$0")" "$@"
fi
