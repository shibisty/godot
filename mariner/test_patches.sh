#!/usr/bin/env bash
# Mariner engine patch series check (Linux / Git Bash).
#
#   test_patches.sh [--repo DIR] [--branch NAME] [--binary GODOT] [--keep]
#
# 1. Fresh git worktree at 4.8-stable (the fork moved from 4.7.2 to 4.8 on 17.12.2026), `git am --3way` mariner/patches/0001..N in order.
# 2. The resulting tree must be identical to the fork commit the patches were exported from (default: HEAD of the
#    repo, i.e. the fork this mariner/ folder is in = github.com/shibisty/godot; --branch takes any ref). README.md,
#    README.ru.md, README.ua.md, README.godot.md, the README's pictures docs/shots/, mariner/ (build, tests, patches) and the fork's CI settings
#    (.pre-commit-config.yaml, .github/CODEOWNERS) are fork-only and not compared.
# 3. `git diff --check` (whitespace errors) over everything the patches touch, thirdparty/ excluded.
# 4. No GLSL line "};" removed and every GLSL block / struct of the changed files ends with ";" (glsl_blocks_check.py;
#    clang-format drops the semicolon of blocks without an instance name: do not run it on GLSL), then clang-format of
#    the version CI pins (.pre-commit-config.yaml) on the C/C++ files the patches change: prek if installed, else git
#    clang-format of that major version on the changed lines.
# 5. With --binary: a Godot editor built with tests=yes from this series - `--help` lists the Mariner command line
#    flags, the Mariner doctest cases pass (`--test --test-case="*Mariner*"`) and every feature patch
#    (NNNN-Mariner-<tag>-*.patch) has test cases tagged [Mariner][<tag>].
#
# --repo: Godot git repo (default: $GODOT_SRC, then the fork this script's mariner/ folder is in). The fork has no
# upstream tags: fetch the base once with
#   git -C <fork> fetch --no-tags https://github.com/godotengine/godot.git tag 4.8-stable
# The repo's own checkout is not touched; the worktree is created in a temporary folder and removed.
# Exit code: 0 = all checks passed, 1 = a check failed, 2 = usage / setup error.

set -u

TAG=4.8-stable
ENGINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATCH_DIR="$ENGINE_DIR/patches"
REPO="${GODOT_SRC:-$(dirname "$ENGINE_DIR")}"
BRANCH=HEAD
BINARY=""
KEEP=0

while [ $# -gt 0 ]; do
	case "$1" in
		--repo) REPO="$2"; shift 2 ;;
		--branch) BRANCH="$2"; shift 2 ;;
		--binary) BINARY="$2"; shift 2 ;;
		--keep) KEEP=1; shift ;;
		-h|--help) sed -n '2,20p' "$0"; exit 0 ;;
		*) echo "unknown argument: $1" >&2; exit 2 ;;
	esac
done

if ! git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1; then
	echo "not a git repo: $REPO (use --repo or GODOT_SRC)" >&2
	exit 2
fi
if ! git -C "$REPO" rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
	echo "tag $TAG not found in $REPO - fetch it once:" >&2
	echo "  git -C \"$REPO\" fetch --no-tags https://github.com/godotengine/godot.git tag $TAG" >&2
	exit 2
fi
shopt -s nullglob
PATCHES=("$PATCH_DIR"/[0-9][0-9][0-9][0-9]-*.patch)
shopt -u nullglob
if [ ${#PATCHES[@]} -eq 0 ]; then
	echo "no patches in $PATCH_DIR" >&2
	exit 2
fi

FAILED=0
fail() {
	echo "FAIL: $*"
	FAILED=1
}
ok() {
	echo "ok:   $*"
}

TMP="$(mktemp -d)"
WT="$TMP/godot"
cleanup() {
	if [ "$KEEP" -eq 1 ]; then
		echo "worktree kept: $WT"
	else
		git -C "$REPO" worktree remove --force "$WT" >/dev/null 2>&1
		rm -rf "$TMP"
		git -C "$REPO" worktree prune >/dev/null 2>&1
	fi
}
trap cleanup EXIT

echo "== Worktree $WT at $TAG"
git -C "$REPO" worktree add -q --detach "$WT" "$TAG" || exit 2

echo "== Applying ${#PATCHES[@]} patches"
for p in "${PATCHES[@]}"; do
	if git -C "$WT" -c user.name=Mariner -c user.email=mariner@local -c core.autocrlf=false am -q --3way "$p" >"$TMP/am.log" 2>&1; then
		ok "$(basename "$p")"
	else
		fail "$(basename "$p") does not apply"
		cat "$TMP/am.log"
		git -C "$WT" am --abort >/dev/null 2>&1
		exit 1
	fi
done

echo "== Tree vs $BRANCH (fork-only README*.md / docs/shots / mariner excluded)"
if REF="$(git -C "$REPO" rev-parse -q --verify "$BRANCH^{commit}")"; then
	if git -C "$WT" diff --quiet HEAD "$REF" -- . ':(exclude)README.md' ':(exclude)README.ru.md' ':(exclude)README.ua.md' ':(exclude)README.godot.md' ':(exclude)docs/shots' ':(exclude)mariner' ':(exclude).pre-commit-config.yaml' ':(exclude).github/CODEOWNERS'; then
		ok "tree identical to $BRANCH ($(git -C "$REPO" rev-parse --short "$REF"))"
	else
		fail "tree differs from $BRANCH (patches not re-exported from the fork?)"
		git -C "$WT" diff --stat HEAD "$REF" -- . ':(exclude)README.md' ':(exclude)README.ru.md' ':(exclude)README.ua.md' ':(exclude)README.godot.md' ':(exclude)docs/shots' ':(exclude)mariner' ':(exclude).pre-commit-config.yaml' ':(exclude).github/CODEOWNERS' | tail -20
	fi
else
	echo "skip: no $BRANCH in $REPO"
fi

echo "== Whitespace (git diff --check, thirdparty/ excluded)"
if git -C "$WT" diff --check "$TAG" HEAD -- . ':(exclude)thirdparty/' >"$TMP/check.log" 2>&1; then
	ok "no whitespace errors"
else
	fail "whitespace errors:"
	head -40 "$TMP/check.log"
fi

echo "== GLSL uniform blocks keep their semicolons"
# clang-format (RemoveSemicolon: true in Godot's .clang-format) treats "uniform Block { ... };" without an instance name
# as a function body and drops the ";" - the shader then fails to compile (Compatibility scene.glsl after E16).
git -C "$WT" diff "$TAG" HEAD -- '*.glsl' ':(exclude)thirdparty/' | awk '/^diff --git/{f=$3} /^-};[[:space:]]*$/{print f}' | sort | uniq -c >"$TMP/semicolons.log"
if [ -s "$TMP/semicolons.log" ]; then
	fail "patches remove \"};\" from GLSL (blocks without an instance name need it):"
	cat "$TMP/semicolons.log"
else
	ok "no \"};\" removed from GLSL"
fi

echo "== GLSL blocks and structs end with \";\" (glsl_blocks_check.py)"
PY=""
command -v python3 >/dev/null 2>&1 && PY=python3
[ -z "$PY" ] && command -v python >/dev/null 2>&1 && PY=python
mapfile -t GFILES < <(git -C "$WT" diff --name-only --diff-filter=AM "$TAG" HEAD -- '*.glsl' ':(exclude)thirdparty/')
if [ -z "$PY" ] || [ ! -f "$ENGINE_DIR/glsl_blocks_check.py" ]; then
	echo "skip: python or glsl_blocks_check.py not found"
elif [ ${#GFILES[@]} -eq 0 ]; then
	echo "skip: no GLSL files changed"
elif (cd "$WT" && "$PY" "$ENGINE_DIR/glsl_blocks_check.py" "${GFILES[@]}") >"$TMP/blocks.log" 2>&1; then
	ok "${#GFILES[@]} GLSL files: every block / struct ends with \";\""
else
	fail "GLSL blocks without \";\" (do not run clang-format on GLSL):"
	cat "$TMP/blocks.log"
fi

echo "== clang-format (the version CI pins in .pre-commit-config.yaml)"
# CI (the "Static checks" job) runs prek: clang-format of the version .pre-commit-config.yaml pins, on whole files.
# Versions format some constructs differently (e.g. "float (&a)[2]"), so the check uses prek when it is installed,
# else a clang-format of the same major version on the changed lines; another version is skipped, not trusted.
mapfile -t CFILES < <(git -C "$WT" diff --name-only --diff-filter=AM "$TAG" HEAD -- '*.c' '*.cpp' '*.h' '*.hpp' '*.mm' ':(exclude)thirdparty/')
PINNED="$(grep -A1 'mirrors-clang-format' "$WT/.pre-commit-config.yaml" | sed -n 's/.*rev: *v\{0,1\}\([0-9]*\).*/\1/p' | head -1)"
if [ ${#CFILES[@]} -eq 0 ]; then
	echo "skip: no C/C++ files changed"
elif command -v prek >/dev/null 2>&1; then
	(cd "$WT" && prek run clang-format --files "${CFILES[@]}") >"$TMP/format.log" 2>&1
	if git -C "$WT" diff --quiet; then
		ok "clang-format clean (prek, ${#CFILES[@]} files, clang-format $PINNED)"
	else
		fail "clang-format (prek) would change (${#CFILES[@]} files checked):"
		git -C "$WT" diff | head -80
		git -C "$WT" checkout -q -- .
	fi
elif command -v git-clang-format >/dev/null 2>&1 && command -v clang-format >/dev/null 2>&1 && [ "$(clang-format --version | sed -n 's/.*version \([0-9]*\).*/\1/p')" = "$PINNED" ]; then
	# git clang-format compares against the index; the worktree is clean after `git am`.
	(cd "$WT" && git clang-format --quiet --diff "$TAG" -- "${CFILES[@]}") >"$TMP/format.diff" 2>&1
	if [ ! -s "$TMP/format.diff" ] || grep -q "^no modified files to format" "$TMP/format.diff" || grep -q "^clang-format did not modify any files" "$TMP/format.diff"; then
		ok "clang-format clean (changed lines, ${#CFILES[@]} files, $(clang-format --version | head -1))"
	else
		fail "clang-format would change (${#CFILES[@]} files checked, $(clang-format --version | head -1)):"
		head -80 "$TMP/format.diff"
	fi
else
	echo "skip: neither prek nor clang-format $PINNED (the version CI pins) is installed"
fi

if [ -n "$BINARY" ]; then
	echo "== Binary $BINARY"
	if [ ! -x "$BINARY" ]; then
		fail "binary not found or not executable: $BINARY"
	else
		HELP="$("$BINARY" --help 2>&1)"
		for flag in --gpu-markers --debug-shaders --generate-spirv-debug-info; do
			if grep -q -- "$flag" <<<"$HELP"; then
				ok "--help lists $flag"
			else
				fail "--help does not list $flag"
			fi
		done
		if "$BINARY" --test --headless --test-case="*Mariner*" >"$TMP/tests.log" 2>&1; then
			ok "Mariner doctest cases: $(grep -E '^\[doctest\] (test cases|assertions)' "$TMP/tests.log" | tr -s ' ' | paste -sd ';')"
		else
			fail "Mariner doctest cases failed:"
			tail -60 "$TMP/tests.log"
		fi
		# Every feature patch (NNNN-Mariner-<tag>-...) has doctest cases tagged [Mariner][<tag>].
		"$BINARY" --test --headless --list-test-cases --test-case="*Mariner*" >"$TMP/cases.log" 2>&1
		for p in "${PATCHES[@]}"; do
			tag="$(basename "$p" | sed -nE 's/^[0-9]{4}-Mariner-([EFGM][0-9]+[a-z]?)-.*/\1/p')"
			[ -z "$tag" ] && continue
			if grep -qF "[Mariner][$tag]" "$TMP/cases.log"; then
				ok "doctest cases for $tag ($(grep -cF "[Mariner][$tag]" "$TMP/cases.log"))"
			else
				fail "no doctest case tagged [Mariner][$tag] ($(basename "$p"))"
			fi
		done
	fi
fi

echo
if [ "$FAILED" -eq 0 ]; then
	echo "PATCH SERIES OK (${#PATCHES[@]} patches)"
	exit 0
fi
echo "PATCH SERIES CHECK FAILED"
exit 1
