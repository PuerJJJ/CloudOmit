plist_value() {
    local plist_path="$1"
    local key_path="$2"
    plutil -extract "$key_path" raw -o - "$plist_path" 2>/dev/null
}

check_signed_universal_bundle() {
    local bundle_path="$1"
    local label="$2"
    local plist_path="$bundle_path/Contents/Info.plist"
    local executable_name=""
    local executable_path=""
    local architectures=""
    local architecture_count=""
    local signature_details=""
    local team_identifier=""
    local provisioning_files=""
    local entitlements_file="$validation_directory/entitlements.plist"
    local entitlement_text=""

    if [ ! -d "$bundle_path" ] || [ -L "$bundle_path" ]; then
        fail "$label is missing or is a symlink"
    fi
    plutil -lint "$plist_path" >/dev/null 2>&1 || fail "$label has an invalid Info.plist"
    executable_name="$(plist_value "$plist_path" CFBundleExecutable)" || fail "$label has no CFBundleExecutable"
    case "$executable_name" in
        ""|*/*|*..*) fail "$label has an unsafe CFBundleExecutable" ;;
    esac
    executable_path="$bundle_path/Contents/MacOS/$executable_name"
    if [ ! -f "$executable_path" ] || [ ! -x "$executable_path" ]; then
        fail "$label has no executable at $executable_path"
    fi
    if LC_ALL=C grep -aFq '/Users/' "$executable_path"; then
        fail "$label contains a build machine user path"
    fi
    architectures="$(lipo -archs "$executable_path" 2>/dev/null | tr -s '[:space:]' ' ')" || fail "$label executable is not a valid universal binary"
    architecture_count="$(printf '%s\n' "$architectures" | wc -w | tr -d '[:space:]')"
    if [ "$architecture_count" -ne 2 ]; then
        fail "$label must contain exactly arm64 and x86_64"
    fi
    case " $architectures " in
        *" arm64 "*) ;;
        *) fail "$label is missing the arm64 slice" ;;
    esac
    case " $architectures " in
        *" x86_64 "*) ;;
        *) fail "$label is missing the x86_64 slice" ;;
    esac
    codesign --verify --all-architectures --strict --verbose=2 "$bundle_path" >/dev/null 2>&1 || fail "$label failed strict code-signature verification"
    local slice=""
    for slice in arm64 x86_64; do
        signature_details="$(codesign --display --arch "$slice" --verbose=4 "$bundle_path" 2>&1)" || fail "$label signature details could not be read"
        if ! grep -Fxq 'Signature=adhoc' <<< "$signature_details"; then
            fail "$label must be ad hoc signed"
        fi
        if grep -Eq '^Authority=' <<< "$signature_details"; then
            fail "$label must not contain a signing certificate authority"
        fi
        team_identifier="$(printf '%s\n' "$signature_details" | sed -n 's/^TeamIdentifier=//p')"
        if [ -n "$team_identifier" ] && [ "$team_identifier" != "not set" ]; then
            fail "$label must not contain a team identifier"
        fi
        if ! provisioning_files="$(find "$bundle_path" \( -iname '*.provisionprofile' -o -iname '*.mobileprovision' -o -iname '*.provisioningprofile' \) -print 2>/dev/null)"; then
            fail "$label could not be checked for provisioning profiles"
        fi
        if [ -n "$provisioning_files" ]; then
            fail "$label contains a provisioning profile"
        fi
        if ! codesign --display --arch "$slice" --entitlements - --xml "$bundle_path" > "$entitlements_file" 2>/dev/null; then
            fail "$label entitlements could not be read"
        fi
        if [ -s "$entitlements_file" ]; then
            plutil -lint "$entitlements_file" >/dev/null 2>&1 || fail "$label has invalid signed entitlements"
            entitlement_text="$(plutil -p "$entitlements_file" 2>/dev/null)" || fail "$label signed entitlements could not be decoded"
            if grep -Eq 'application-identifier|com\.apple\.developer\.|ProvisionedDevices|get-task-allow|keychain-access-groups|beta-reports-active|aps-environment' <<< "$entitlement_text"; then
                fail "$label contains provisioning or development entitlements"
            fi
        fi
    done
}

validate_app_bundle() {
    local bundle_path="$1"
    local label="$2"
    local extension_bundle="$bundle_path/Contents/PlugIns/CloudOmitFinder.appex"
    local main_plist="$bundle_path/Contents/Info.plist"
    local extension_plist="$extension_bundle/Contents/Info.plist"
    local appex_count=""
    local main_identifier=""
    local extension_identifier=""
    local extension_point=""
    local main_package_type=""
    local extension_package_type=""
    local main_executable=""
    local extension_executable=""
    local app_version=""
    local extension_version=""
    local app_build_version=""
    local extension_build_version=""
    local app_minimum_version=""
    local extension_minimum_version=""

    if [ "$(basename "$bundle_path")" != "CloudOmit.app" ]; then
        fail "$label must be named CloudOmit.app"
    fi
    if [ ! -d "$bundle_path" ] || [ -L "$bundle_path" ]; then
        fail "$label is missing or is a symlink"
    fi
    if [ ! -d "$extension_bundle" ] || [ -L "$extension_bundle" ]; then
        fail "$label is missing Contents/PlugIns/CloudOmitFinder.appex"
    fi
    if ! appex_count="$(find "$bundle_path/Contents/PlugIns" -maxdepth 1 -mindepth 1 -type d -name '*.appex' -print 2>/dev/null | wc -l | tr -d '[:space:]')"; then
        fail "$label PlugIns directory could not be inspected"
    fi
    if [ "$appex_count" -ne 1 ]; then
        fail "$label must embed exactly one app extension"
    fi
    plutil -lint "$main_plist" >/dev/null 2>&1 || fail "$label has an invalid Info.plist"
    plutil -lint "$extension_plist" >/dev/null 2>&1 || fail "$label extension has an invalid Info.plist"
    main_identifier="$(plist_value "$main_plist" CFBundleIdentifier)" || fail "$label has no CFBundleIdentifier"
    extension_identifier="$(plist_value "$extension_plist" CFBundleIdentifier)" || fail "$label extension has no CFBundleIdentifier"
    if [ "$main_identifier" != "io.github.puerjjj.CloudOmit" ]; then
        fail "$label has an unexpected CFBundleIdentifier"
    fi
    if [ "$extension_identifier" != "io.github.puerjjj.CloudOmit.Finder" ]; then
        fail "$label extension has an unexpected CFBundleIdentifier"
    fi
    extension_point="$(plist_value "$extension_plist" NSExtension.NSExtensionPointIdentifier)" || fail "$label extension has no NSExtensionPointIdentifier"
    if [ "$extension_point" != "com.apple.FinderSync" ]; then
        fail "$label extension is not a Finder Sync extension"
    fi
    main_package_type="$(plist_value "$main_plist" CFBundlePackageType)" || fail "$label has no CFBundlePackageType"
    extension_package_type="$(plist_value "$extension_plist" CFBundlePackageType)" || fail "$label extension has no CFBundlePackageType"
    if [ "$main_package_type" != "APPL" ]; then
        fail "$label CFBundlePackageType must be APPL"
    fi
    if [ "$extension_package_type" != "XPC!" ]; then
        fail "$label extension CFBundlePackageType must be XPC!"
    fi
    main_executable="$(plist_value "$main_plist" CFBundleExecutable)" || fail "$label has no CFBundleExecutable"
    extension_executable="$(plist_value "$extension_plist" CFBundleExecutable)" || fail "$label extension has no CFBundleExecutable"
    if [ "$main_executable" != "CloudOmit" ]; then
        fail "$label CFBundleExecutable must be CloudOmit"
    fi
    if [ "$extension_executable" != "CloudOmitFinder" ]; then
        fail "$label extension CFBundleExecutable must be CloudOmitFinder"
    fi
    app_version="$(plist_value "$main_plist" CFBundleShortVersionString)" || fail "$label has no CFBundleShortVersionString"
    extension_version="$(plist_value "$extension_plist" CFBundleShortVersionString)" || fail "$label extension has no CFBundleShortVersionString"
    if ! grep -Eq '^[0-9A-Za-z][0-9A-Za-z._+-]*$' <<< "$app_version"; then
        fail "$label has an unsafe CFBundleShortVersionString"
    fi
    if [ "$app_version" != "$extension_version" ]; then
        fail "$label and extension versions do not match"
    fi
    app_build_version="$(plist_value "$main_plist" CFBundleVersion)" || fail "$label has no CFBundleVersion"
    extension_build_version="$(plist_value "$extension_plist" CFBundleVersion)" || fail "$label extension has no CFBundleVersion"
    if ! grep -Eq '^[0-9A-Za-z][0-9A-Za-z._+-]*$' <<< "$app_build_version"; then
        fail "$label has an unsafe CFBundleVersion"
    fi
    if [ "$app_build_version" != "$extension_build_version" ]; then
        fail "$label and extension build versions do not match"
    fi
    app_minimum_version="$(plist_value "$main_plist" LSMinimumSystemVersion)" || fail "$label has no LSMinimumSystemVersion"
    extension_minimum_version="$(plist_value "$extension_plist" LSMinimumSystemVersion)" || fail "$label extension has no LSMinimumSystemVersion"
    if ! grep -Eq '^[0-9]+(\.[0-9]+){1,2}$' <<< "$app_minimum_version"; then
        fail "$label has an invalid LSMinimumSystemVersion"
    fi
    if [ "$app_minimum_version" != "$extension_minimum_version" ]; then
        fail "$label and extension minimum system versions do not match"
    fi
    cmp -s "$bundle_path/Contents/Resources/LICENSE" "$license_path" || fail "$label lacks the matching MIT license"
    check_signed_universal_bundle "$extension_bundle" "$label/Contents/PlugIns/CloudOmitFinder.appex"
    check_signed_universal_bundle "$bundle_path" "$label"
    codesign --verify --all-architectures --deep --strict --verbose=2 "$bundle_path" >/dev/null 2>&1 || fail "$label failed deep strict code-signature verification"
    printf '%s\n' "$app_version"
}
