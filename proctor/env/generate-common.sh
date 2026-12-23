#!/bin/sh
# Sourced by the generate-*.sh readers after project.sh. They run on the trusted
# host and read what the tested gopamin generated, so none of them may follow a
# symbolic link out of the project: these exit 2 instead.
: "${project:?project is not set: source project.sh first}"
refuse() {
	echo "refused: $1" >&2
	exit 2
}

# no_link_path <path below the project>: the project folder and every component
# of the path must not be a symbolic link, and the path must name a regular file.
no_link_path() {
	[ ! -L "$project" ] || refuse "the project folder is a symbolic link: $project"
	[ -d "$project" ] || refuse "no project folder: $project"
	rest=$1
	at=$project
	while [ -n "$rest" ]; do
		part=${rest%%/*}
		case $rest in
		*/*) rest=${rest#*/} ;;
		*) rest= ;;
		esac
		[ -n "$part" ] || continue
		at=$at/$part
		[ ! -L "$at" ] || refuse "a symbolic link in the path: $at"
	done
	[ -f "$at" ] || refuse "not a regular file: $at"
}

# no_links: nothing in the project, .git included, may be anything but a regular
# file or a folder (no symbolic link, FIFO, socket or device), before a tool
# walks the whole folder.
no_links() {
	[ ! -L "$project" ] || refuse "the project folder is a symbolic link: $project"
	[ -d "$project" ] || refuse "no project folder: $project"
	odd=$(find "$project" ! -type f ! -type d -print | head -n 1)
	[ -z "$odd" ] || refuse "the project holds something other than files and folders: $odd"
}
