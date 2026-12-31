#!/bin/sh
# Read a bootstrap root without running any programs from it.
set -eu

root=${1:-/var/jb}
if [ "$#" -gt 1 ]; then
    printf 'Usage: sh %s [bootstrap-root]\n' "$0" >&2
    exit 2
fi
case "$root" in
    /*) ;;
    *) printf '%s\n' 'Use an absolute bootstrap root path.' >&2; exit 2 ;;
esac
if ! root=$(CDPATH= cd -P -- "$root" 2>/dev/null && pwd -P); then
    printf '%s\n' 'Bootstrap root is missing or unreadable.' >&2
    exit 1
fi
printf 'Bootstrap root: %s\n' "$root"

status="$root/var/lib/dpkg/status"
if [ ! -r "$status" ]; then
    status="$root/Library/dpkg/status"
fi
printf '\nPackage\tArchitecture\tVersion\tState\n'
if [ -r "$status" ] && [ -f "$status" ]; then
    LC_ALL=C awk '
        function emit(   id) {
            if (package == "") return
            id = tolower(package " " name)
            if (id ~ /sileo|zebra|snowboard|preferenceloader|ellekit|installer|trollstore/ ||
                package == "apt" || package == "dpkg" || package == "dhinakg-keyring" ||
                (state != "" && state !~ /^(install|hold) ok installed$/))
                printf "%s\t%s\t%s\t%s\n", package, arch, version, state
        }
        /^[[:space:]]*$/ {
            emit()
            package = name = arch = version = state = ""
            next
        }
        /^[^[:space:]][^:]+:/ {
            colon = index($0, ":")
            field = tolower(substr($0, 1, colon - 1))
            value = substr($0, colon + 1)
            sub(/^[[:space:]]+/, "", value)
            sub(/[[:space:]]+$/, "", value)
            if (field == "package") package = value
            if (field == "name") name = value
            if (field == "architecture") arch = value
            if (field == "version") version = value
            if (field == "status") state = value
        }
        END { emit() }
    ' "$status"
else
    printf 'Cannot read %s\n' "$status"
fi

printf '\nInstalled preference and tweak files\n'
for path in \
    Library/PreferenceLoader/Preferences \
    Library/PreferenceBundles \
    Library/MobileSubstrate/DynamicLibraries \
    usr/lib/TweakInject
do
    printf '\n[%s]\n' "$path"
    if [ -d "$root/$path" ]; then
        ls -lab "$root/$path"
    else
        printf '%s\n' 'Directory missing'
    fi
done

plist_tool=$(command -v plutil || :)
script_dir=$(CDPATH= cd -P -- "$(dirname "$0")" && pwd -P)
printf '\nSnowBoard preferences check\n'
if ! sh "$script_dir/snowboard.sh" check "$root"; then
    printf '%s\n' 'SnowBoard or PreferenceLoader files need review'
fi

printf '\nApplication bundles\n'
if [ ! -d "$root/Applications" ]; then
    printf '%s\n' 'Applications directory missing'
    exit 0
fi
for app in "$root/Applications"/*.app; do
    [ -e "$app" ] || [ -L "$app" ] || continue
    printf '\n[%s]\n' "${app##*/}"
    if [ -L "$app" ] || [ ! -d "$app" ]; then
        printf '%s\n' 'Bundle is a symlink or not a directory'
        continue
    fi
    info="$app/Info.plist"
    if [ -L "$info" ] || [ ! -f "$info" ] || [ ! -r "$info" ]; then
        printf '%s\n' 'Info.plist missing, unreadable or a symlink'
        continue
    fi
    if [ -z "$plist_tool" ]; then
        printf '%s\n' 'Info.plist present; plutil unavailable'
        continue
    fi
    if ! "$plist_tool" -lint "$info" >/dev/null 2>&1; then
        printf '%s\n' 'Info.plist could not be validated by plutil'
        continue
    fi
    identifier=$("$plist_tool" -extract CFBundleIdentifier raw -o - "$info" 2>/dev/null || :)
    executable=$("$plist_tool" -extract CFBundleExecutable raw -o - "$info" 2>/dev/null || :)
    minimum=$("$plist_tool" -extract MinimumOSVersion raw -o - "$info" 2>/dev/null || :)
    printf 'CFBundleIdentifier: %s\n' "${identifier:-not read}"
    printf 'MinimumOSVersion: %s\n' "${minimum:-not read}"
    printf 'CFBundleExecutable: %s\n' "${executable:-not read}"
    case "$executable" in
        ''|*/*|.|..) printf '%s\n' 'Executable name missing, invalid or unsupported by plutil'; continue ;;
    esac
    if [ -L "$app/$executable" ] || [ ! -f "$app/$executable" ]; then
        printf '%s\n' 'Executable missing or a symlink'
    elif [ ! -x "$app/$executable" ]; then
        printf '%s\n' 'Executable file has no execute access'
    elif command -v file >/dev/null 2>&1; then
        file -b "$app/$executable"
    fi
done
