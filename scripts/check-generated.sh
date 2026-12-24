#!/bin/sh
cd "$(dirname -- "$0")/.." || exit 2
export GOPAMIN_NO_UPDATE_CHECK=1 GOWORK=off
scratch=$(mktemp -d "${TMPDIR:-/tmp}/check-generated.XXXXXX") || exit 2
trap 'rm -rf "$scratch"' EXIT
trap 'exit 1' HUP INT TERM
go build -o "$scratch/gopamin" . || exit 2
cat >"$scratch/shapes" <<'SHAPES'
-t hello-world
-t api -b kafka -d postgres -o otel -a jwt -s swagger -c github
-t api -p graphql -b rabbitmq -d mysql -a jwt
-t api -p grpc -b redis -d mongodb -o otel -a jwt
-t api -p mcp -b redis -d sqlite -a jwt -o otel --audit
-t web-app -b rabbitmq -d sqlite -o otel
-t worker -b redis -d cassandra -o otel
-t worker -b kafka -d dynamodb
SHAPES

generate_and_check() {
	name=$1
	shift
	(cd "$scratch" && ./gopamin new -n "$name" "$@") >"$scratch/$name.log" 2>&1 || {
		cat "$scratch/$name.log"
		return 1
	}
	sh scripts/check-covered.sh "$scratch/$name" && make -C "$scratch/$name" --no-print-directory check
}

count=0
: >"$scratch/failed"
while IFS= read -r shape; do
	count=$((count + 1))
	echo "== gopamin new $shape"
	IFS=' '
	generate_and_check "project$count" $shape </dev/null || echo "$shape" >>"$scratch/failed"
done <"$scratch/shapes"

if [ -s "$scratch/failed" ]; then
	echo "check-generated: these projects weren't created or failed make check:"
	sed 's/^/  gopamin new /' "$scratch/failed"
	exit 1
fi
echo "check-generated: make check passes in a project of each of the $count shapes"
