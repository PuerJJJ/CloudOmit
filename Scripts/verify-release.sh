#!/usr/bin/env bash
set -euo pipefail

fail() {
    printf 'verify-release.sh: %s\n' "$*" >&2
    exit 1
}

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/validate-bundle.sh"

if [ "$#" -gt 1 ]; then
    fail "usage: verify-release.sh [release-directory-or-artifact]"
fi

script_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
repository_root="$(cd "$script_directory/.." && pwd -P)"
release_argument="${1:-$repository_root/build/release}"
license_path="$repository_root/LICENSE"
system_link_target="/Applications"

while [ "$release_argument" != "/" ] && [ "${release_argument%/}" != "$release_argument" ]; do
    release_argument="${release_argument%/}"
done
if [ -L "$release_argument" ]; then
    fail "release argument must not be a symlink"
fi
if [ -d "$release_argument" ]; then
    release_directory="$(cd "$release_argument" && pwd -P)"
elif [ -f "$release_argument" ]; then
    release_parent="$(cd "$(dirname "$release_argument")" && pwd -P)"
    release_directory="$release_parent"
else
    fail "release directory or artifact not found: $release_argument"
fi
if [ ! -f "$license_path" ] || [ -L "$license_path" ]; then
    fail "LICENSE is missing or is a symlink"
fi
if [ ! -d "$system_link_target" ] || [ -L "$system_link_target" ]; then
    fail "system Applications directory is unavailable: $system_link_target"
fi

checksums_path="$release_directory/SHA256SUMS.txt"
if [ ! -f "$checksums_path" ] || [ -L "$checksums_path" ]; then
    fail "missing or unsafe SHA256SUMS.txt"
fi

dmg_filename=""
zip_filename=""
checksum_count=0
while IFS= read -r checksum_line || [ -n "$checksum_line" ]; do
    if [ -z "$checksum_line" ]; then
        fail "SHA256SUMS.txt contains a blank line"
    fi
    checksum_hash="${checksum_line%%  *}"
    if [ "$checksum_hash" = "$checksum_line" ]; then
        fail "SHA256SUMS.txt has a malformed entry"
    fi
    if ! printf '%s' "$checksum_hash" | grep -Eq '^[0-9a-f]{64}$'; then
        fail "SHA256SUMS.txt has an invalid digest"
    fi
    checksum_name="${checksum_line#*  }"
    case "$checksum_name" in
        CloudOmit-*-universal.dmg)
            if [ -n "$dmg_filename" ]; then
                fail "SHA256SUMS.txt lists multiple DMG files"
            fi
            dmg_filename="$checksum_name"
            ;;
        CloudOmit-*-universal.zip)
            if [ -n "$zip_filename" ]; then
                fail "SHA256SUMS.txt lists multiple ZIP files"
            fi
            zip_filename="$checksum_name"
            ;;
        *)
            fail "SHA256SUMS.txt lists an unexpected file"
            ;;
    esac
    checksum_count=$((checksum_count + 1))
done < "$checksums_path"
if [ "$checksum_count" -ne 2 ] || [ -z "$dmg_filename" ] || [ -z "$zip_filename" ]; then
    fail "SHA256SUMS.txt must list exactly one DMG and one ZIP"
fi
dmg_stem="${dmg_filename%.dmg}"
zip_stem="${zip_filename%.zip}"
if [ "$dmg_stem" != "$zip_stem" ]; then
    fail "DMG and ZIP filenames do not share a version"
fi
release_version="${dmg_stem#CloudOmit-}"
release_version="${release_version%-universal}"
if ! printf '%s' "$release_version" | grep -Eq '^[0-9A-Za-z][0-9A-Za-z._+-]*$'; then
    fail "release filenames contain an unsafe version"
fi

dmg_path="$release_directory/$dmg_filename"
zip_path="$release_directory/$zip_filename"
if [ ! -f "$dmg_path" ] || [ -L "$dmg_path" ]; then
    fail "missing or unsafe DMG: $dmg_path"
fi
if [ ! -f "$zip_path" ] || [ -L "$zip_path" ]; then
    fail "missing or unsafe ZIP: $zip_path"
fi
(
    cd "$release_directory"
    shasum -a 256 -c "SHA256SUMS.txt"
) || fail "SHA-256 verification failed"

temporary_root="${TMPDIR:-/tmp}"
while [ "$temporary_root" != "/" ] && [ "${temporary_root%/}" != "$temporary_root" ]; do
    temporary_root="${temporary_root%/}"
done
work_directory="$(mktemp -d "$temporary_root/cloudomit-verify.XXXXXX")"
validation_directory="$work_directory"
mount_directory="$work_directory/mount"
unzip_directory="$work_directory/unzip"
mkdir "$mount_directory" "$unzip_directory"
mount_attempted="false"

cleanup() {
    local exit_status="$?"
    local detach_succeeded="true"
    trap - EXIT INT TERM
    if [ "$mount_attempted" = "true" ]; then
        if ! hdiutil detach -quiet "$mount_directory" >/dev/null 2>&1; then
            if ! hdiutil detach -force -quiet "$mount_directory" >/dev/null 2>&1; then
                detach_succeeded="false"
                printf 'verify-release.sh: failed to detach %s\n' "$mount_directory" >&2
            fi
        fi
    fi
    if [ "$detach_succeeded" != "true" ]; then
        exit_status=1
    fi
    if [ "$detach_succeeded" = "true" ] && [ -d "$work_directory" ] && [ ! -L "$work_directory" ]; then
        case "$work_directory" in
            "$temporary_root"/cloudomit-verify.*)
                rm -rf "$work_directory"
                ;;
        esac
    fi
    exit "$exit_status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mount_attempted="true"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount_directory" "$dmg_path" > "$work_directory/attach-output.txt" || fail "failed to attach DMG read-only"

shopt -s nullglob
mounted_entries=("$mount_directory"/*)
shopt -u nullglob
if [ "${#mounted_entries[@]}" -ne 3 ]; then
    fail "DMG root must contain only CloudOmit.app, LICENSE, and Applications"
fi
for mounted_entry in "${mounted_entries[@]}"; do
    case "${mounted_entry##*/}" in
        CloudOmit.app|LICENSE|Applications) ;;
        *) fail "DMG contains an unexpected root entry: ${mounted_entry##*/}" ;;
    esac
done

mounted_app="$mount_directory/CloudOmit.app"
mounted_license="$mount_directory/LICENSE"
mounted_link="$mount_directory/Applications"
if [ ! -d "$mounted_app" ] || [ -L "$mounted_app" ]; then
    fail "DMG is missing CloudOmit.app"
fi
if [ ! -f "$mounted_license" ] || [ -L "$mounted_license" ]; then
    fail "DMG is missing LICENSE"
fi
if ! cmp -s "$mounted_license" "$license_path"; then
    fail "DMG LICENSE does not match the repository MIT license"
fi
if ! grep -q '^MIT License$' "$mounted_license"; then
    fail "DMG LICENSE is not the MIT license"
fi
if [ ! -L "$mounted_link" ]; then
    fail "DMG is missing the Applications symlink"
fi
mounted_link_target="$(readlink "$mounted_link")"
if [ "$mounted_link_target" != "$system_link_target" ]; then
    fail "DMG Applications link must target $system_link_target"
fi

mounted_version="$(validate_app_bundle "$mounted_app" "DMG CloudOmit.app")"
if [ "$mounted_version" != "$release_version" ]; then
    fail "DMG app version does not match the release filename"
fi

if ! zip_listing="$(unzip -Z1 "$zip_path" 2>/dev/null)"; then
    fail "ZIP archive listing failed"
fi
if [ -z "$zip_listing" ]; then
    fail "ZIP archive is empty"
fi
while IFS= read -r archive_entry; do
    if [ -z "$archive_entry" ]; then
        continue
    fi
    case "$archive_entry" in
        CloudOmit.app/|CloudOmit.app/*) ;;
        *) fail "ZIP contains an unexpected top-level entry: $archive_entry" ;;
    esac
    case "/$archive_entry/" in
        */../*|*/./*) fail "ZIP contains an unsafe path: $archive_entry" ;;
    esac
done <<< "$zip_listing"

ditto -x -k "$zip_path" "$unzip_directory" || fail "ZIP archive could not be extracted"
shopt -s nullglob
zip_entries=("$unzip_directory"/*)
shopt -u nullglob
if [ "${#zip_entries[@]}" -ne 1 ] || [ "${zip_entries[0]##*/}" != "CloudOmit.app" ]; then
    fail "ZIP must round-trip to exactly one top-level CloudOmit.app"
fi
zip_app="$unzip_directory/CloudOmit.app"
zip_version="$(validate_app_bundle "$zip_app" "ZIP CloudOmit.app")"
if [ "$zip_version" != "$release_version" ]; then
    fail "ZIP app version does not match the release filename"
fi

printf 'Verified %s\n' "$dmg_filename"
printf 'Verified %s\n' "$zip_filename"
printf 'Verified %s\n' "SHA256SUMS.txt"
