#!/bin/bash
set -euo pipefail

version=5.3.110
sha256=b902c127d89f43c3c61543234fc8037433f30273d5c8b70217543b15a40c64f9
url="https://download.linphone.org/releases/ios/linphone-sdk-$version.zip"
package_dir="$(cd -- "$(dirname -- "$0")" && pwd)"
cache_dir="$package_dir/.sdk"
installation="$cache_dir/$version"
sdk_files=linphone-sdk/apple-darwin

if [[ $# -gt 1 ]]; then
    printf 'Usage: %s [linphone-sdk-%s.zip]\n' "$0" "$version" >&2
    exit 2
fi

is_installed() {
    [[ -f "$installation/.sha256" && "$(cat "$installation/.sha256")" == "$sha256" &&
       -f "$installation/$sdk_files/share/linphonesw/LinphoneWrapper.swift" &&
       -f "$installation/$sdk_files/XCFrameworks/linphone.xcframework/Info.plist" ]]
}

if is_installed; then
    printf 'Linphone SDK %s is ready.\n' "$version"
    exit 0
fi
if [[ -e "$installation" || -L "$installation" ]]; then
    printf 'Move the incomplete SDK at %s before reinstalling.\n' "$installation" >&2
    exit 1
fi

mkdir -p "$cache_dir"
staging="$(mktemp -d "$cache_dir/.install.XXXXXXXX")"
relative_sdk="${staging##*/}/unpacked"
cleanup() {
    if [[ "$(readlink "$installation" 2>/dev/null || true)" != "$relative_sdk" ]]; then
        rm -rf -- "$staging"
    fi
}
trap cleanup EXIT

if [[ $# -eq 1 ]]; then
    archive="$1"
else
    archive="$staging/sdk.zip"
    curl --fail --location --retry 3 --silent --show-error --output "$archive" "$url"
fi
actual_sha256="$(shasum -a 256 < "$archive" | cut -d ' ' -f 1)"
if [[ "$actual_sha256" != "$sha256" ]]; then
    printf 'Checksum mismatch for the Linphone SDK %s archive.\n' "$version" >&2
    exit 1
fi

ditto -x -k "$archive" "$staging/unpacked"
test -f "$staging/unpacked/$sdk_files/share/linphonesw/LinphoneWrapper.swift"
test -f "$staging/unpacked/$sdk_files/XCFrameworks/linphone.xcframework/Info.plist"
printf '%s\n' "$sha256" > "$staging/unpacked/.sha256"
if [[ $# -eq 0 ]]; then
    rm -- "$archive"
fi

if ! ln -sh "$relative_sdk" "$installation" 2>/dev/null && ! is_installed; then
    printf 'Could not install the Linphone SDK at %s.\n' "$installation" >&2
    exit 1
fi
printf 'Linphone SDK %s is ready.\n' "$version"
