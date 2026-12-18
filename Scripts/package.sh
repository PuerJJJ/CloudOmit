#!/usr/bin/env bash
set -euo pipefail

fail() {
    printf 'package.sh: %s\n' "$*" >&2
    exit 1
}

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/validate-bundle.sh"

if [ "$#" -gt 1 ]; then
    fail "usage: package.sh [path-to-CloudOmit.app]"
fi

script_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
repository_root="$(cd "$script_directory/.." && pwd -P)"
build_directory="$repository_root/build"
release_directory="$build_directory/release"
input_app="${1:-$build_directory/DerivedData/Build/Products/Release/CloudOmit.app}"
license_path="$repository_root/LICENSE"
system_link_target="/Applications"

while [ "$input_app" != "/" ] && [ "${input_app%/}" != "$input_app" ]; do
    input_app="${input_app%/}"
done
if [ -L "$input_app" ]; then
    fail "input app path must not be a symlink"
fi
if [ ! -d "$input_app" ]; then
    fail "input app not found: $input_app"
fi
if [ "$(basename "$input_app")" != "CloudOmit.app" ]; then
    fail "input app must be named CloudOmit.app"
fi
input_parent="$(cd "$(dirname "$input_app")" 2>/dev/null && pwd -P)" || fail "input app parent directory is unavailable"
app_path="$input_parent/CloudOmit.app"
if [ -L "$app_path" ]; then
    fail "input app path must not be a symlink"
fi
if [ ! -f "$license_path" ] || [ -L "$license_path" ]; then
    fail "LICENSE is missing or is a symlink"
fi
if [ ! -d "$system_link_target" ] || [ -L "$system_link_target" ]; then
    fail "system Applications directory is unavailable: $system_link_target"
fi

temporary_root="${TMPDIR:-/tmp}"
while [ "$temporary_root" != "/" ] && [ "${temporary_root%/}" != "$temporary_root" ]; do
    temporary_root="${temporary_root%/}"
done
work_directory="$(mktemp -d "$temporary_root/cloudomit-package.XXXXXX")"
validation_directory="$work_directory"

cleanup() {
    local exit_status="$?"
    trap - EXIT INT TERM
    if [ -d "$work_directory" ] && [ ! -L "$work_directory" ]; then
        case "$work_directory" in
            "$temporary_root"/cloudomit-package.*)
                rm -rf "$work_directory"
                ;;
        esac
    fi
    exit "$exit_status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

app_version="$(validate_app_bundle "$app_path" "CloudOmit.app")"

if [ -L "$build_directory" ]; then
    fail "refusing symlink build directory: $build_directory"
fi
if [ -e "$build_directory" ] && [ ! -d "$build_directory" ]; then
    fail "build path is not a directory: $build_directory"
fi
mkdir -p "$build_directory"
if [ -L "$release_directory" ]; then
    fail "refusing symlink release directory: $release_directory"
fi
if [ -e "$release_directory" ] && [ ! -d "$release_directory" ]; then
    fail "release path is not a directory: $release_directory"
fi
mkdir -p "$release_directory"

dmg_name="CloudOmit-${app_version}-universal.dmg"
zip_name="CloudOmit-${app_version}-universal.zip"
dmg_destination="$release_directory/$dmg_name"
zip_destination="$release_directory/$zip_name"
checksum_destination="$release_directory/SHA256SUMS.txt"

for destination_path in "$dmg_destination" "$zip_destination" "$checksum_destination"; do
    if [ -L "$destination_path" ]; then
        fail "refusing symlink output path: $destination_path"
    fi
    if [ -e "$destination_path" ] && [ ! -f "$destination_path" ]; then
        fail "refusing non-file output path: $destination_path"
    fi
done

stage_directory="$work_directory/stage"
artifact_directory="$work_directory/artifacts"
mkdir "$stage_directory" "$artifact_directory"
ditto --norsrc --noextattr "$app_path" "$stage_directory/CloudOmit.app"
ditto --norsrc --noextattr "$license_path" "$stage_directory/LICENSE"
if [ -e "$stage_directory/Applications" ] || [ -L "$stage_directory/Applications" ]; then
    fail "staging path already contains Applications"
fi
ln -s "$system_link_target" "$stage_directory/Applications"
if [ ! -L "$stage_directory/Applications" ] || [ "$(readlink "$stage_directory/Applications")" != "$system_link_target" ]; then
    fail "staged Applications link does not target the system directory"
fi

temporary_dmg_path="$artifact_directory/$dmg_name"
temporary_zip_path="$artifact_directory/$zip_name"
temporary_checksum_path="$artifact_directory/SHA256SUMS.txt"

hdiutil create -quiet -volname "CloudOmit" -srcfolder "$stage_directory" -ov -format UDZO -fs HFS+ "$temporary_dmg_path"
(
    cd "$stage_directory"
    ditto -c -k --norsrc --noextattr --keepParent "CloudOmit.app" "$temporary_zip_path"
)
(
    cd "$artifact_directory"
    shasum -a 256 "$dmg_name" "$zip_name" > "SHA256SUMS.txt"
)

bash "$script_directory/verify-release.sh" "$artifact_directory"

mv -f "$temporary_dmg_path" "$dmg_destination"
mv -f "$temporary_zip_path" "$zip_destination"
mv -f "$temporary_checksum_path" "$checksum_destination"

printf 'Packaged %s\n' "$dmg_destination"
printf 'Packaged %s\n' "$zip_destination"
printf 'Wrote %s\n' "$checksum_destination"
