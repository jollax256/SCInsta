#!/usr/bin/env bash
#
# Builds jogram.ipa: takes the decrypted Instagram IPA in this folder and adds the SCInsta mod.
#
#   1. Put your decrypted Instagram .ipa in this folder (any file name)
#   2. Double-click this file, or run: ./jogram_builder/build.command
#
# Your original IPA is never modified. Everything downloaded stays in .tools (delete it to reset).

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$HERE")"
TOOLS="$HERE/.tools"
WORK="$HERE/.work"
LOG="$HERE/build.log"
OUTPUT="$HERE/jogram.ipa"

# Pinned versions, so a change made by someone else can't break the build
THEOS_COMMIT="90af1a6c481f59c42fe2c8ea5a69dcc7a26d197a"
LOGOS_COMMIT="a62370066a97e36d59b200a9fa10c5091f5e8972" # newer versions break %orig (see buildapp.yml)
CYAN_COMMIT="740d3716dcd98c20c000f12cdb88f1f0b2a533a4"
SDK="iPhoneOS16.2.sdk"
LDID_BASE="https://github.com/ProcursusTeam/ldid/releases/download/v2.1.5-procursus8"
IPAPATCH_BASE="https://github.com/asdfzxcvbn/ipapatch/releases/download/v2.1.3"

say()  { printf '\033[1;32m==> %s\033[0m\n' "$1"; }
fail() { printf '\033[1;31mError: %s\033[0m\n' "$1" >&2; exit 1; }

# Run a slow command quietly; show the end of its output if it fails
quiet() {
    local label="$1"; shift
    say "$label"
    if ! "$@" >>"$LOG" 2>&1; then
        tail -n 30 "$LOG" >&2
        fail "\"$label\" failed. Full log: $LOG"
    fi
}

# ── Checks ──
[ "$(uname -s)" = "Darwin" ] || fail "This script only runs on macOS."
case "$HERE" in *" "*) fail "The build tools can't handle spaces in folder names. Move SCInsta to a path without spaces." ;; esac
xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1 \
    || fail "Xcode is needed. Install it from the App Store, open it once, then try again."
[ -n "$(ls -A "$REPO/modules/FLEXing/libflex/FLEX" 2>/dev/null)" ] \
    || fail "FLEXing is missing. Run this in the SCInsta folder: git submodule update --init --recursive"

# Exactly one input IPA, ignoring our own output
INPUT=""
for ipa in "$HERE"/*.[iI][pP][aA]; do
    [ -f "$ipa" ] || continue
    [ "$(basename "$ipa" | tr '[:upper:]' '[:lower:]')" = "jogram.ipa" ] && continue
    [ -z "$INPUT" ] || fail "Found more than one IPA in $HERE. Leave only the one you want to use."
    INPUT="$ipa"
done
[ -n "$INPUT" ] || fail "No IPA found. Put your decrypted Instagram .ipa in: $HERE"

: > "$LOG"

plist="$(mktemp -t jogram)"
trap 'rm -f "$plist"' EXIT
unzip -p "$INPUT" 'Payload/*.app/Info.plist' -x 'Payload/*.app/*/*' > "$plist" 2>>"$LOG" \
    || fail "$(basename "$INPUT") isn't a valid IPA."
bundle_id="$(plutil -extract CFBundleIdentifier raw -o - "$plist" 2>/dev/null || true)"
ig_version="$(plutil -extract CFBundleShortVersionString raw -o - "$plist" 2>/dev/null || true)"
[ "$bundle_id" = "com.burbn.instagram" ] \
    || fail "$(basename "$INPUT") isn't Instagram (its app ID is \"${bundle_id:-unknown}\")."
say "Using $(basename "$INPUT") (Instagram $ig_version)"

# ── Tools (first run only) ──
# Each is downloaded to a temporary name and renamed when complete, so an interrupted download is retried.
case "$(uname -m)" in
    arm64)
        LDID_FILE="ldid_macosx_arm64";   LDID_SHA="99b8c3052c188184e259b9c512f8ceb7c40ca89e44c99bb96b38c4bd635ff4df"
        IPAPATCH_FILE="ipapatch.macos-arm64"; IPAPATCH_SHA="05df2e7310b041891892cf152ce6bbd93574880bf147b96d775051fad796737f" ;;
    *)
        LDID_FILE="ldid_macosx_x86_64";  LDID_SHA="d15baf446b7908b202210f3d852e8ba794c6fba4d7f83fe55f9db89b2a2ff9f6"
        IPAPATCH_FILE="ipapatch.macos-amd64"; IPAPATCH_SHA="0577fd7af013991c4e8b24b7a05146d2dd8b0650e1d017c3c538264a34ada0b3" ;;
esac

get_binary() { # url sha256 name
    [ -x "$TOOLS/bin/$3" ] && return 0
    curl -fsSL --retry 3 -o "$TOOLS/bin/$3.part" "$1" || return 1
    echo "$2  $TOOLS/bin/$3.part" | shasum -a 256 -c - || return 1
    chmod +x "$TOOLS/bin/$3.part" && mv "$TOOLS/bin/$3.part" "$TOOLS/bin/$3"
}

checkout_commit() { # url commit dir
    git init -q "$3" \
        && git -C "$3" fetch -q --depth 1 "$1" "$2" \
        && git -C "$3" checkout -q FETCH_HEAD
}

get_theos() {
    [ -d "$TOOLS/theos" ] && return 0
    local tmp="$TOOLS/theos.part"
    rm -rf "$tmp"
    checkout_commit https://github.com/theos/theos "$THEOS_COMMIT" "$tmp" \
        && git -C "$tmp" remote add origin https://github.com/theos/theos \
        && git -C "$tmp" submodule update -q --init --recursive --depth 1 --jobs 4 \
        && git -C "$tmp/vendor/logos" fetch -q --depth 1 origin "$LOGOS_COMMIT" \
        && git -C "$tmp/vendor/logos" checkout -q "$LOGOS_COMMIT" \
        && mv "$tmp" "$TOOLS/theos"
}

get_sdk() {
    [ -d "$TOOLS/$SDK" ] && return 0
    local tmp="$TOOLS/sdks.part"
    rm -rf "$tmp"
    git clone -q -n --depth 1 --filter=tree:0 https://github.com/xybp888/iOS-SDKs "$tmp" \
        && git -C "$tmp" sparse-checkout set --no-cone "$SDK" \
        && git -C "$tmp" checkout -q \
        && mv "$tmp/$SDK" "$TOOLS/$SDK" \
        && rm -rf "$tmp"
}

get_cyan() {
    [ -f "$TOOLS/cyan/.ready" ] && return 0
    rm -rf "$TOOLS/cyan"
    # Apple's python3 comes with Xcode, so it is always there
    /usr/bin/python3 -m venv "$TOOLS/cyan" \
        && "$TOOLS/cyan/bin/python" -m pip install -q --disable-pip-version-check \
            "https://github.com/asdfzxcvbn/pyzule-rw/archive/$CYAN_COMMIT.zip" \
        && touch "$TOOLS/cyan/.ready"
}

get_tools() {
    local pids="" pid ok=0
    get_theos & pids="$pids $!"
    get_sdk   & pids="$pids $!"
    get_cyan  & pids="$pids $!"
    get_binary "$LDID_BASE/$LDID_FILE" "$LDID_SHA" ldid & pids="$pids $!"
    get_binary "$IPAPATCH_BASE/$IPAPATCH_FILE" "$IPAPATCH_SHA" ipapatch & pids="$pids $!"
    for pid in $pids; do wait "$pid" || ok=1; done
    [ "$ok" = 0 ] || return 1
    ln -sfn "$TOOLS/$SDK" "$TOOLS/theos/sdks/$SDK"
}

mkdir -p "$TOOLS/bin"
quiet "Getting build tools (the first run downloads them, which can take several minutes)" get_tools

export THEOS="$TOOLS/theos"
export PATH="$TOOLS/bin:$TOOLS/cyan/bin:$PATH"

# ── Build ──
# Uses a copy of the project, so your own build files and packages folder are left alone
rm -rf "$WORK"
mkdir -p "$WORK"
trap 'rm -f "$plist"; rm -rf "$WORK"' EXIT
rsync -a --exclude .git --exclude .theos --exclude /packages --exclude "/$(basename "$HERE")" "$REPO/" "$WORK/"
mkdir -p "$WORK/packages"
ln "$INPUT" "$WORK/packages/com.burbn.instagram.ipa" 2>/dev/null \
    || cp "$INPUT" "$WORK/packages/com.burbn.instagram.ipa"

# Compile several files at once, leaving some CPU cores free for the rest of the Mac
CORES="$(sysctl -n hw.ncpu)"
JOBS=$(( CORES * 2 / 3 )); [ "$JOBS" -ge 1 ] || JOBS=1

build_ipa() ( cd "$WORK" && MAKEFLAGS="-j$JOBS" ./build.sh sideload )
quiet "Building the mod and adding it to Instagram (this takes a few minutes)" build_ipa

BUILT="$WORK/packages/SCInsta-sideloaded.ipa"
[ -f "$BUILT" ] || fail "The build finished without making an IPA. Full log: $LOG"
unzip -l "$BUILT" '*/Frameworks/SCInsta.dylib' >/dev/null 2>&1 || fail "The mod is missing from the new IPA. Full log: $LOG"

mv -f "$BUILT" "$OUTPUT"
say "Done! Instagram $ig_version with the mod: $OUTPUT"
