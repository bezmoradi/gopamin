#!/bin/sh
# Prints one YAML file of a generated project as JSON: generate-yaml.sh <project> <path>.
# Proctor reads only JSON output, so this reads the YAML gopamin writes: block
# mappings and sequences, flow sequences and mappings of scalars, plain, quoted
# and block (| and >) scalars, and comments. Anything else (anchors, tags, several
# documents, a repeated key, a sequence at its key's indentation, a flow
# collection inside another) exits 1 naming the line, so a file it can't read
# fails the step instead of reading as something else. Plain true, false, null, ~
# and integers become JSON values of their type; every other scalar, floats
# included, is text. Keys are always text, so GitHub's on: stays "on".
set -eu
# shellcheck source=proctor/env/project.sh
. "$(dirname "$0")/project.sh"
# shellcheck source=proctor/env/generate-common.sh
. "$(dirname "$0")/generate-common.sh"
case ${2:-} in
'' | /* | .. | ../* | */.. | */../*)
	echo "not a path inside the project: '${2:-}'" >&2
	exit 2
	;;
esac
no_link_path "$2"
exec awk '
function fail(msg) {
	if (!failed) printf "%s:%d: %s\n", FILENAME, NR, msg >"/dev/stderr"
	failed = 1
	exit 1
}
function trim(s) { sub(/^[ ]+/, "", s); sub(/[ ]+$/, "", s); return s }
function jstr(s) {
	gsub(/\\/, "\\\\", s)
	gsub(/"/, "\\\"", s)
	gsub(/\t/, "\\t", s)
	gsub(/\n/, "\\n", s)
	return "\"" s "\""
}
function endblock(   r, i, last, brk) {
	last = bn
	while (last > 0 && bl[last] == "") last--
	r = ""
	brk = 1
	for (i = 1; i <= last; i++) {
		if (blk == "|") r = r (i > 1 ? "\n" : "") bl[i]
		else if (bl[i] == "") { r = r "\n"; brk = 1 }
		else { r = r (brk ? "" : " ") bl[i]; brk = 0 }
	}
	if (last > 0 && chomp != "-") r = r "\n"
	if (chomp == "+") for (i = last + 1; i <= bn; i++) r = r "\n"
	emit(jstr(r))
	blk = ""
}
function emit(s) { buf = buf s }
function comma() { if (cnt[sp]++ > 0) emit(",") }
function push(t, at) {
	sp++
	typ[sp] = t
	ind[sp] = at
	cnt[sp] = 0
	fid[sp] = ++frames
	emit(t == "map" ? "{" : "[")
}
function pop() {
	emit(typ[sp] == "map" ? "}" : "]")
	sp--
}
function isitem(b) { return b == "-" || substr(b, 1, 2) == "- " }
function keyat(b,   q, j, c) {
	q = substr(b, 1, 1)
	if (q == "\"" || q == "\047") {
		j = index(substr(b, 2), q)
		if (j == 0) return 0
		key = substr(b, 2, j - 1)
		if (key ~ /\\/) return 0
		c = j + 2
		if (substr(b, c, 1) != ":") return 0
	} else {
		if (!match(b, /^[$A-Za-z0-9_.\/][$A-Za-z0-9_.\/{}-]*:/)) return 0
		c = RLENGTH
		key = substr(b, 1, c - 1)
	}
	if (substr(b, c + 1, 1) != "" && substr(b, c + 1, 1) != " ") return 0
	return c
}
function iskey(b) { return keyat(b) > 0 }
function nocomment(s,   i, ch, q, prev) {
	q = ""
	prev = " "
	for (i = 1; i <= length(s); i++) {
		ch = substr(s, i, 1)
		if (q != "") {
			if (q == "\"" && ch == "\\") { i++; continue }
			if (ch == q) q = ""
			prev = ch
			continue
		}
		if ((ch == "\"" || ch == "\047") && (prev == " " || prev == "[" || prev == "{" || prev == ",")) q = ch
		else if (ch == "#" && prev == " ") return substr(s, 1, i - 1)
		prev = ch
	}
	return s
}
function items(s, out,   n, i, ch, q, cur) {
	n = 0
	cur = ""
	q = ""
	for (i = 1; i <= length(s); i++) {
		ch = substr(s, i, 1)
		if (q != "") {
			cur = cur ch
			if (q == "\"" && ch == "\\") { i++; cur = cur substr(s, i, 1); continue }
			if (ch == q) q = ""
			continue
		}
		if ((ch == "\"" || ch == "\047") && trim(cur) == "") { q = ch; cur = cur ch; continue }
		if (ch == "[" || ch == "]" || ch == "{" || ch == "}") fail("a flow collection inside a flow collection")
		if (ch == ",") {
			if (trim(cur) == "") fail("an empty item in a flow collection")
			out[++n] = trim(cur)
			cur = ""
			continue
		}
		cur = cur ch
	}
	if (q != "") fail("an unterminated quoted scalar")
	if (trim(cur) != "") out[++n] = trim(cur)
	else if (n > 0) fail("an empty item in a flow collection")
	return n
}
function scalar(v,   c, inner, n, i, list, k, kv, r, f) {
	c = substr(v, 1, 1)
	if (c == "\"") {
		if (length(v) < 2 || substr(v, length(v)) != "\"") fail("an unterminated double-quoted scalar")
		inner = substr(v, 2, length(v) - 2)
		r = inner
		gsub(/\\[\\"\/bfnrt]/, "", r)
		gsub(/\\u[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]/, "", r)
		if (r ~ /[\\"]/) fail("a double-quoted scalar with an escape JSON does not have")
		return "\"" inner "\""
	}
	if (c == "\047") {
		if (length(v) < 2 || substr(v, length(v)) != "\047") fail("an unterminated single-quoted scalar")
		inner = substr(v, 2, length(v) - 2)
		gsub(/\047\047/, "\047", inner)
		return jstr(inner)
	}
	if (c == "[") {
		if (substr(v, length(v)) != "]") fail("an unterminated flow sequence")
		n = items(substr(v, 2, length(v) - 2), list)
		r = "["
		for (i = 1; i <= n; i++) r = r (i > 1 ? "," : "") scalar(list[i])
		return r "]"
	}
	if (c == "{") {
		if (substr(v, length(v)) != "}") fail("an unterminated flow mapping")
		n = items(substr(v, 2, length(v) - 2), list)
		r = "{"
		f = ++frames
		for (i = 1; i <= n; i++) {
			c = keyat(list[i])
			if (!c) fail("a flow mapping entry that is not key: value")
			k = key
			if ((f, k) in seen) fail("the key " k " twice")
			seen[f, k] = 1
			kv = trim(substr(list[i], c + 1))
			r = r (i > 1 ? "," : "") jstr(k) ":" (kv == "" ? "null" : scalar(kv))
		}
		return r "}"
	}
	if (c ~ /[&*!|>%@`]/) fail("YAML this reader does not take: " v)
	if (v ~ /: / || v ~ /:$/) fail("a plain scalar holding \": \"")
	if (v == "true" || v == "false" || v == "null") return v
	if (v == "~") return "null"
	if (v ~ /^-?(0|[1-9][0-9]*)$/) return v
	return jstr(v)
}
function entry(at, b,   k, v, c) {
	c = keyat(b)
	if (!c) fail("a line that is not key: value or - item")
	k = key
	if ((fid[sp], k) in seen) fail("the key " k " twice")
	seen[fid[sp], k] = 1
	v = trim(substr(b, c + 1))
	comma()
	emit(jstr(k) ":")
	if (v ~ /^[|>][-+]?$/) {
		blk = substr(v, 1, 1)
		chomp = substr(v, 2)
		bpar = at
		bind = 0
		bn = 0
	} else if (v == "") {
		pending = 1
		pat = at
	} else emit(scalar(v))
}
{
	line = $0
	sub(/\r$/, "", line)
	if (blk != "") {
		if (line ~ /^[ ]*$/) { bl[++bn] = ""; next }
		match(line, /^ */)
		if (RLENGTH > bpar) {
			if (!bind) bind = RLENGTH
			if (RLENGTH < bind) fail("a block scalar line indented less than its first line")
			if (blk == ">" && RLENGTH > bind) fail("a more-indented line in a folded scalar")
			bl[++bn] = substr(line, bind + 1)
			next
		}
		endblock()
	}
	if (line ~ /^(---|\.\.\.)/ || line ~ /^%/) fail("a document marker or directive")
	if (line ~ /^ *\t/) fail("a tab in the indentation")
	line = nocomment(line)
	sub(/[ \t]+$/, "", line)
	if (line == "") next
	match(line, /^ */)
	at = RLENGTH
	b = substr(line, at + 1)
	if (pending) {
		pending = 0
		if (at > pat) push(isitem(b) ? "seq" : "map", at)
		else if (at == pat && isitem(b)) fail("a sequence at its key'"'"'s indentation")
		else emit("null")
	}
	while (sp > 0 && at < ind[sp]) pop()
	if (sp == 0) {
		if (started) fail("a second top-level value")
		started = 1
		push(isitem(b) ? "seq" : "map", at)
	}
	if (at != ind[sp]) fail("an indentation that matches no enclosing collection")
	if (isitem(b)) {
		if (typ[sp] != "seq") fail("a - item inside a mapping")
		comma()
		rest = substr(b, 2)
		sub(/^ +/, "", rest)
		if (rest == "") fail("an empty - item")
		if (iskey(rest)) {
			push("map", at + length(b) - length(rest))
			entry(ind[sp], rest)
		} else emit(scalar(rest))
	} else {
		if (typ[sp] != "map") fail("a key: value inside a sequence")
		entry(at, b)
	}
}
END {
	if (failed) exit 1
	if (blk != "") endblock()
	if (!started) fail("no YAML value")
	if (pending) emit("null")
	while (sp > 0) pop()
	print buf
}
' "$project/$2"
