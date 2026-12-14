#!/usr/bin/env bash
# Builds a Godot web export template (web_nothreads_release) from the unmodified Godot source with one of the
# profiles in profiles/, and with --upload attaches it to this repo's release "web-template".
#
#   ./build.sh <godot_version> <profile> <work_dir> [--upload]   build it (e.g. ./build.sh 4.8 2d /abs/path/wt-build)
#   ./build.sh --key <godot_version> <profile>                   print the file name (its key)
#   ./build.sh --url <godot_version> <profile>                   print its public download URL
#
# The key is web_nothreads_release-<godot>-em<emscripten>-<profile>-<hash>.zip. The Emscripten version is the one
# Godot's own web CI pins for that tag (.github/workflows/web_builds.yml), so it is looked up, not chosen. The hash
# covers the profile's option lines (not its comments): editing an option makes a new key. A file on the release is
# never replaced (--upload refuses a key that is already there), so a game that pins a name always gets the same file.
#
# <work_dir> keeps the toolchain and sources between runs (emsdk, godot-<version>, a scons venv; a few GB). Give it as
# an absolute path. Needs bash, git, curl and Python 3.10+, and the GitHub CLI (gh) for --upload; runs in Git Bash on
# Windows, on Linux and on macOS. The compile runs at below-normal priority on Windows and Linux.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
release_repo="Hazno/godot-web-templates"
release_tag="web-template"

sha256() {
	if command -v sha256sum > /dev/null; then sha256sum "$@" | cut -d' ' -f1; else shasum -a 256 "$@" | cut -d' ' -f1; fi
}
ncpu() {
	if command -v nproc > /dev/null; then nproc; else sysctl -n hw.ncpu; fi
}

mode=build
case "${1:-}" in
	--key|--url) mode="${1#--}"; shift ;;
esac
godot_version="${1:?godot version, e.g. 4.8 or 4.7.2}"
profile="${2:?profile: one of $(cd "$here/profiles" && ls *.py | sed 's/\.py$//' | tr '\n' ' ')}"
profile_file="$here/profiles/$profile.py"
[ -f "$profile_file" ] || { echo "No profile $profile_file" >&2; exit 1; }

godot_raw="https://raw.githubusercontent.com/godotengine/godot/${godot_version}-stable"
workflow_url="$godot_raw/.github/workflows/web_builds.yml"
if ! workflow=$(curl -fsSL "$workflow_url" 2> /dev/null); then
	echo "No Godot release ${godot_version}-stable ($workflow_url)" >&2
	exit 1
fi
em_version=$(printf '%s\n' "$workflow" | sed -n 's/^[[:space:]]*EM_VERSION:[[:space:]]*//p' | head -1 | tr -d "\"'\r ")
[ -n "$em_version" ] || { echo "No EM_VERSION in $workflow_url" >&2; exit 1; }
options_hash=$(grep -vE '^[[:space:]]*(#|$)' "$profile_file" | tr -d '\r' | sha256 | cut -c1-12)
asset="web_nothreads_release-${godot_version}-em${em_version}-${profile}-${options_hash}.zip"
case "$mode" in
	key) echo "$asset"; exit 0 ;;
	url) echo "https://github.com/$release_repo/releases/download/$release_tag/$asset"; exit 0 ;;
esac

# emsdk needs Python 3.10+. macOS's own python3 is 3.9, so versioned names (Homebrew's python3.12) are tried too; on
# Windows "python3" can be the Store stub, which fails the check like any other miss.
PYTHON=
for p in python3 python3.14 python3.13 python3.12 python3.11 python3.10 python; do
	if "$p" -c 'import sys; sys.exit(sys.version_info < (3, 10))' > /dev/null 2>&1; then PYTHON=$p; break; fi
done
[ -n "$PYTHON" ] || { echo "Needs Python 3.10 or newer on PATH (emsdk does)" >&2; exit 1; }
export EMSDK_PYTHON="$(command -v "$PYTHON")"

work="${3:?work dir (absolute)}"
upload="${4:-}"
case "$upload" in
	"") ;;
	--upload)
		if gh release view "$release_tag" --repo "$release_repo" --json assets -q '.assets[].name' 2> /dev/null \
			| grep -qxF "$asset"; then
			echo "$asset is already on the release; a published file is never replaced." >&2
			exit 1
		fi ;;
	*) echo "Unknown option $upload (expected --upload)" >&2; exit 1 ;;
esac
echo "== $asset"
mkdir -p "$work"
cd "$work"

if [ ! -d emsdk ]; then
	git clone --depth 1 https://github.com/emscripten-core/emsdk.git emsdk
fi
(cd emsdk && git pull --ff-only -q && ./emsdk install "$em_version" && ./emsdk activate "$em_version")
# shellcheck source=/dev/null
EMSDK_QUIET=1 source emsdk/emsdk_env.sh
# Godot runs `node node_modules/.bin/google-closure-compiler` (platform/web/emscripten_helpers.py). On Windows that
# file is npm's POSIX shell shim, which node cannot parse: make it a script that loads the compiler's CLI. Written on
# every run: activating another Emscripten version replaces the folder.
case "${OSTYPE:-}" in
	msys*|cygwin*)
		printf "require('../google-closure-compiler/cli.js');\n" \
			> emsdk/upstream/emscripten/node_modules/.bin/google-closure-compiler ;;
esac

src="godot-${godot_version}"
if [ ! -d "$src" ]; then
	git clone --depth 1 --branch "${godot_version}-stable" https://github.com/godotengine/godot.git "$src"
fi

if [ ! -d venv ]; then
	"$PYTHON" -m venv venv
fi
if [ -f venv/Scripts/activate ]; then source venv/Scripts/activate; else source venv/bin/activate; fi
python -m pip install -q --upgrade scons zstandard   # zstandard: Godot's build compresses generated headers

cd "$src"
case "${OSTYPE:-}" in
	msys*|cygwin*)
		# Godot hands Closure its externs in EMCC_CLOSURE_ARGS, which Emscripten splits like a shell: Windows
		# backslashes vanish. Forward slashes survive (idempotent; fails loudly if Godot's line changes).
		if ! grep -q 'ext.abspath.replace' platform/web/SCsub; then
			grep -q '" --externs " + ext.abspath$' platform/web/SCsub
			sed -i 's|" --externs " + ext.abspath$|" --externs " + ext.abspath.replace("\\\\", "/")|' platform/web/SCsub
		fi
		grep -q 'ext.abspath.replace("\\\\", "/")' platform/web/SCsub ;;
esac
# platform, target and threads must be on the command line: SConstruct reads them before the profile file
args=(platform=web target=template_release threads=no "profile=$profile_file" "-j$(ncpu)")
case "${OSTYPE:-}" in
	msys*|cygwin*) cmd.exe //c start "" //belownormal //wait //b scons "${args[@]}" ;;
	darwin*) scons "${args[@]}" ;;
	*) nice -n 10 scons "${args[@]}" ;;
esac
# Copied with LF line endings: on Windows, Emscripten writes godot.js with CRLF (the template is otherwise the same
# as a Linux build, apart from backslashes in the engine's error-message source paths).
python - bin/godot.web.template_release.wasm32.nothreads.zip "$work/$asset" <<'EOF'
import sys, zipfile
out = zipfile.ZipFile(sys.argv[2], "w", zipfile.ZIP_DEFLATED, compresslevel=9)
with zipfile.ZipFile(sys.argv[1]) as src, out as dst:
	for info in src.infolist():
		data = src.read(info)
		if info.filename.endswith((".js", ".html")):
			data = data.replace(b"\r\n", b"\n")
		dst.writestr(info, data)
EOF
cd "$work"
ls -la "$asset"

if [ "$upload" = "--upload" ]; then
	gh release view "$release_tag" --repo "$release_repo" > /dev/null 2>&1 || gh release create "$release_tag" \
		--repo "$release_repo" --title "Web export templates" \
		--notes "Godot web export templates, one file per key. See the README for which to pick and how to use one."
	gh release upload "$release_tag" "$work/$asset" --repo "$release_repo"
fi
