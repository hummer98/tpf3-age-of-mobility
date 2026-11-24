#!/usr/bin/env bash
# Commits one feature without touching anyone else's work in the shared
# working tree: several people add features here at once, and
# content/features/index.lua, mod.json and strings.json hold everyone's
# lines. The commit is built in a private git index from HEAD plus
#   content/features/<name>.lua, content/features/<name>/ (if any),
#   tests/features/<name>_test.lua, tests/features/<name>/ (if any),
#   any extra paths given after the message file,
#   HEAD's index.lua with this feature's line added,
#   the generated files (mod.json, strings.json, build id, modinfo) made from exactly that,
# and tested in a clean copy of that tree before HEAD moves.
#
#   tools/commit_feature.sh [--dry-run] <name> <message-file> [extra paths...]
#
# --dry-run: build and test, commit nothing.
# The shared git index (what `git add` fills) is not used; after a commit
# only the committed paths in it are reset to the new HEAD, so `git status`
# stays truthful for them. The working tree is never changed.
set -euo pipefail

dry=0
if [[ ${1:-} == --dry-run ]]; then dry=1; shift; fi
name=${1:-}
msg=${2:-}
if [[ -z $name || -z $msg ]]; then
	echo "usage: tools/commit_feature.sh [--dry-run] <name> <message-file> [extra paths...]" >&2
	exit 2
fi
shift 2
extra=("$@")

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
if ! [[ $name =~ ^[a-z][a-z0-9_]*$ ]] || [[ $name == *__* || $name == *_ ]]; then
	echo "bad feature name: $name" >&2
	exit 2
fi
[[ -f $msg ]] || { echo "message file not found: $msg" >&2; exit 2; }
[[ -f content/features/$name.lua ]] || { echo "missing content/features/$name.lua" >&2; exit 2; }
[[ -f tests/features/${name}_test.lua ]] || { echo "missing tests/features/${name}_test.lua" >&2; exit 2; }

# no identity, no commit: say so now rather than after the tests
if (( ! dry )); then
	for who in GIT_AUTHOR_IDENT GIT_COMMITTER_IDENT; do
		git var "$who" >/dev/null 2>&1 || {
			echo "no git identity: set git config user.name and user.email, or GIT_AUTHOR_NAME / GIT_AUTHOR_EMAIL and GIT_COMMITTER_NAME / GIT_COMMITTER_EMAIL" >&2
			exit 2
		}
	done
fi

gitdir=$(git rev-parse --absolute-git-dir)
# one commit at a time: HEAD is read at the start and moved at the end
exec 9>"$gitdir/age_of_mobility_commit.lock"
flock 9

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export GIT_INDEX_FILE="$tmp/index"
parent=$(git rev-parse HEAD)
git read-tree "$parent"

paths=("content/features/$name.lua" "tests/features/${name}_test.lua")
# a helper directory counts when it exists now or in HEAD: -A also commits
# its removal
for d in "content/features/$name" "tests/features/$name"; do
	if [[ -d $d ]] || [[ -n $(git ls-tree "$parent" -- "$d") ]]; then paths+=("$d"); fi
done
paths+=("${extra[@]}")
git add -A -- "${paths[@]}"

stage() { # <path> <file>
	local blob
	blob=$(git hash-object -w "$2")
	git update-index --add --cacheinfo "100644,$blob,$1"
}

git show "$parent:content/features/index.lua" | luajit tools/index_add.lua "$name" > "$tmp/index.lua"
stage content/features/index.lua "$tmp/index.lua"

# the tree as it would be committed, generated files rebuilt inside it
git checkout-index -a --prefix="$tmp/tree/"
(cd "$tmp/tree" && luajit tools/generate.lua >/dev/null)
# keep in step with GENERATED in tools/generate.lua (a test checks)
generated=(mod.json strings.json content/core/build.lua content/mod.script.lua _metadata/modinfo.json)
for g in "${generated[@]}"; do stage "$g" "$tmp/tree/$g"; done

echo "== tests on the tree to be committed (HEAD + $name)"
if ! (cd "$tmp/tree" && luajit tests/run.lua > "$tmp/test.log" 2>&1); then
	grep -v '^PASS' "$tmp/test.log" >&2 || true
	echo "tests failed: nothing committed" >&2
	exit 1
fi
tail -n 1 "$tmp/test.log"

if (( dry )); then
	echo "dry run: nothing committed"
	git diff --cached --stat "$parent"
	exit 0
fi

tree=$(git write-tree)
if [[ $tree == $(git rev-parse "$parent^{tree}") ]]; then
	echo "nothing to commit: HEAD already has $name as it is"
	exit 0
fi

cp "$msg" "$tmp/msg"
# the author and committer are yours, as for any git commit: git config
# user.name / user.email, or GIT_AUTHOR_* / GIT_COMMITTER_* (checked at the
# start, before the tests)
commit=$(git commit-tree "$tree" -p "$parent" -F "$tmp/msg")
# compare-and-swap: refuses if HEAD moved despite the lock
git update-ref -m "commit: feature $name" HEAD "$commit" "$parent"
unset GIT_INDEX_FILE
# the commit is made; a busy shared index (someone's git status holding
# index.lock) must not turn that into a failure that invites a re-run
git reset -q -- content/features/index.lua "${generated[@]}" "${paths[@]}" ||
	echo "warning: committed, but the shared git index could not be refreshed (run: git reset -q -- ${paths[*]})" >&2
git log --oneline -1
