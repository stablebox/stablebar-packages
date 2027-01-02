#!/bin/bash
set -euo pipefail
umask 077

# StableBar scopes this state to the current configuration on this Mac.
: "${STABLEBAR_STATE_DIR:?Missing StableBar state folder}"
: "${PACKAGE_DIR:?Missing StableBar package folder}"
cd "$PACKAGE_DIR"
cache="$STABLEBAR_STATE_DIR/ripple-dock"
if [[ -L "$cache" ]]; then
    echo "Unexpected symlink at the Ripple Dock cache" >&2
    exit 1
fi
/bin/mkdir -p "$cache"

# StableBar restarts a stream on completion of its widget's mouse action.
# Pass the display number once to that new process. Never poll while idle.
if [[ ${1-} == hover ]]; then
    : "${SID:?Missing display number}"
    marker=$(/usr/bin/mktemp "$cache/entered.XXXXXXXX")
    printf '%s' "$SID" > "$marker"
    /bin/mv -f "$marker" "$cache/entered"
    exit 0
fi

# Cache the native helper by source and build recipe. Each concurrent cold
# start builds in a separate folder and publishes only a complete executable.
sources=(src/Dock.swift src/HoverPanel.swift src/Magnification.swift src/main.swift)
key=$(/bin/cat scripts/dock.sh "${sources[@]}" | /usr/bin/shasum -a 256)
helper="$cache/dock-$(/usr/bin/uname -m)-${key%% *}"
if [[ -L "$helper" || -d "$helper" ]]; then
    echo "Unexpected Ripple Dock helper path" >&2
    exit 1
fi
if [[ ! -x "$helper" || ! -f "$helper" ]]; then
    if ! /usr/bin/xcode-select -p >/dev/null 2>&1; then
        echo 'Ripple Dock needs the Xcode Command Line Tools for its first build.' >&2
        exit 1
    fi
    work=$(/usr/bin/mktemp -d "$cache/build.XXXXXXXX")
    trap '/bin/rm -rf "$work"' EXIT
    /usr/bin/swiftc -swift-version 5 -whole-module-optimization -Osize \
        -module-cache-path "${CLANG_MODULE_CACHE_PATH:-$work/modules}" "${sources[@]}" -o "$work/dock"
    /bin/mv -f "$work/dock" "$helper"
    /bin/rm -rf "$work"
    trap - EXIT
fi

exec "$helper" "$@"
