#!/bin/sh
# Collect local diagnostics in an archive owned by the caller.
set -eu
umask 077

output_dir=${1:-/var/mobile/Documents}
bootstrap_root=${2:-/var/jb}
if [ "$#" -gt 2 ]; then
    printf 'Usage: sh %s [output-directory] [bootstrap-root]\n' "$0" >&2
    exit 2
fi
for path in "$output_dir" "$bootstrap_root"; do
    case "$path" in
        /*) ;;
        *) printf 'Expected an absolute path: %s\n' "$path" >&2; exit 2 ;;
    esac
done
script_dir=$(CDPATH= cd -P -- "$(dirname "$0")" && pwd -P)
mkdir -p "$output_dir"
stamp=$(date -u '+%Y%m%dT%H%M%SZ')
staging=$(mktemp -d "$output_dir/.dopamine-diagnostics.XXXXXXXX")
trap 'rm -rf "$staging"' 0
trap 'exit 130' INT
trap 'exit 143' TERM
report="$staging/report"
mkdir "$report" "$report/commands" "$report/crashes"
status="$report/commands/status.txt"
: > "$status"

capture() {
    capture_name=$1
    shift
    if command -v "$1" >/dev/null 2>&1; then
        capture_result=0
        "$@" >"$report/commands/$capture_name.txt" 2>&1 || capture_result=$?
        printf '%s: exit %s\n' "$capture_name" "$capture_result" >>"$status"
    else
        printf '%s: unavailable\n' "$capture_name" >>"$status"
    fi
}

capture uname uname -a
capture ios_build sysctl -n kern.osversion
capture date date -u
capture sw_vers sw_vers
capture mounts mount
capture processes ps aux
capture bootstrap sh "$script_dir/../Bootstrap/audit.sh" "$bootstrap_root"
if [ "$bootstrap_root" = /var/jb ] && [ -x /var/jb/usr/bin/dpkg-query ]; then
    capture packages /var/jb/usr/bin/dpkg-query -W -f='${Package}\t${Version}\t${Status}\n'
    capture package_audit /var/jb/usr/bin/dpkg --audit
fi
if [ "${DOPAMINE_SKIP_UNIFIED_LOG:-0}" != 1 ]; then
    capture recent_system_log log show --last 20m --style compact
else
    printf '%s\n' 'recent_system_log: skipped by caller' >>"$status"
fi

for source_dir in /var/mobile/Library/Logs/CrashReporter /Library/Logs/CrashReporter; do
    label=$(printf '%s' "$source_dir" | tr / _)
    if [ ! -d "$source_dir" ]; then
        printf 'crash source missing or inaccessible: %s\n' "$source_dir" >>"$status"
        continue
    fi
    destination="$report/crashes/$label"
    mkdir "$destination"
    if ! find "$source_dir" -type f \( -name '*.ips' -o -name '*.crash' -o -name '*.panic' -o -name 'panic-full*' \) \
        -exec sh -c '
            source_dir=$1
            destination=$2
            status=$3
            shift 3
            for source_file do
                relative=${source_file#"$source_dir"/}
                target="$destination/$relative"
                if ! mkdir -p "$(dirname "$target")" || ! cp "$source_file" "$target"; then
                    printf "copy failed: %s\n" "$source_file" >>"$status"
                fi
            done
        ' sh "$source_dir" "$destination" "$status" {} + 2>>"$status"; then
        printf 'failed to scan crash source: %s\n' "$source_dir" >>"$status"
    fi
done

archive="$output_dir/dopamine-diagnostics-$stamp-${staging##*.}.tar.gz"
tar -czf "$staging/report.tar.gz" -C "$staging" report
ln "$staging/report.tar.gz" "$archive"
printf '%s\n' "$archive"
