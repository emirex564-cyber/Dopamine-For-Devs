#!/bin/sh
set -eu

usage() {
    printf 'Usage: sh %s check [bootstrap-root] | plan | repair\n' "$0" >&2
    exit 2
}

action=${1:-check}
root=${2:-/var/jb}
case "$action" in
    check) [ "$#" -le 2 ] || usage ;;
    plan|repair) [ "$#" -eq 1 ] || usage ;;
    *) usage ;;
esac
case "$root" in
    /*) ;;
    *) usage ;;
esac

check_files() {
    status="$root/var/lib/dpkg/status"
    [ -r "$status" ] || status="$root/Library/dpkg/status"
    if [ ! -r "$status" ] || [ ! -f "$status" ]; then
        printf '%s\n' 'Missing readable dpkg status database' >&2
        return 1
    fi
    failures=0
    if ! LC_ALL=C awk '
        function record(   configured) {
            configured = (state == "install ok installed" || state == "hold ok installed")
            if (package == "com.spark.snowboard" && configured && arch == "iphoneos-arm64") snowboard = version
            if (package == "preferenceloader" && configured && (arch == "iphoneos-arm64" || arch == "all")) loader = version
        }
        /^[[:space:]]*$/ { record(); package = state = arch = version = ""; next }
        /^Package: / { package = substr($0, 10) }
        /^Status: / { state = substr($0, 9) }
        /^Architecture: / { arch = substr($0, 15) }
        /^Version: / { version = substr($0, 10) }
        END {
            record()
            print "SnowBoard (iphoneos-arm64): " (snowboard ? snowboard : "not fully installed")
            print "PreferenceLoader: " (loader ? loader : "not fully installed")
            exit !(snowboard && loader)
        }
    ' "$status"; then
        failures=1
    fi

    for file in \
        Library/PreferenceLoader/Preferences/SnowboardPrefs.plist \
        Library/PreferenceBundles/SnowboardPrefs.bundle/Info.plist \
        Library/PreferenceBundles/SnowboardPrefs.bundle/SnowboardPrefs
    do
        if [ -f "$root/$file" ] && [ -s "$root/$file" ] && [ -r "$root/$file" ]; then
            printf 'Present: %s\n' "$file"
        else
            printf 'Missing, empty or unreadable: %s\n' "$file"
            failures=1
        fi
    done
    return "$failures"
}

if [ "$action" = check ]; then
    check_files
    exit
fi

apt="$root/usr/bin/apt-get"
if [ ! -x "$apt" ]; then
    printf '%s\n' 'The device bootstrap apt-get is unavailable.' >&2
    exit 1
fi
if [ "$action" = plan ]; then
    exec "$apt" -s --no-remove install --reinstall com.spark.snowboard:iphoneos-arm64 preferenceloader
fi
if [ "$(id -u)" != 0 ]; then
    printf '%s\n' 'Repair requires a root session on the iPhone.' >&2
    exit 1
fi
"$apt" --no-remove install --reinstall com.spark.snowboard:iphoneos-arm64 preferenceloader
check_files
