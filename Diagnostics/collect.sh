#!/bin/sh
# Collects local diagnostics only. It does not change jailbreak or app state.
set -u
umask 077

output_dir=${1:-/var/mobile/Documents}
case "$output_dir" in
    /*) ;;
    *) printf '%s\n' 'Output directory must be an absolute path' >&2; exit 2 ;;
esac
mkdir -p "$output_dir" || exit 1
stamp=$(date -u '+%Y%m%dT%H%M%SZ')
work_dir="$output_dir/dopamine-diagnostics-$stamp-$$"
archive="$work_dir.tar.gz"
mkdir -p "$work_dir/commands" "$work_dir/crashes" || exit 1

capture() {
    name=$1
    shift
    if command -v "$1" >/dev/null 2>&1; then
        "$@" >"$work_dir/commands/$name.txt" 2>&1
        result=$?
        printf '%s: exit %s\n' "$name" "$result" >>"$work_dir/commands/status.txt"
    else
        printf '%s: unavailable\n' "$name" >>"$work_dir/commands/status.txt"
    fi
}

capture uname uname -a
capture date date -u
capture sw_vers sw_vers
capture mounts mount
capture processes ps aux
capture packages dpkg-query -W -f='${Package}\t${Version}\t${Status}\n'
capture package_audit dpkg --audit
capture jailbreak_paths ls -ld /var/jb /var/jb/Applications /var/jb/Library/PreferenceBundles /var/jb/Library/PreferenceLoader/Preferences
capture apps ls -la /var/jb/Applications
capture preference_bundles ls -la /var/jb/Library/PreferenceBundles
capture preference_entries ls -la /var/jb/Library/PreferenceLoader/Preferences
capture recent_system_log log show --last 20m --style compact

for source_dir in /var/mobile/Library/Logs/CrashReporter /Library/Logs/CrashReporter; do
    if [ -d "$source_dir" ]; then
        prefix=$(printf '%s' "$source_dir" | tr / _)
        find "$source_dir" -type f \( -name '*.ips' -o -name '*.crash' -o -name '*.panic' -o -name 'panic-full*' \) -print >"$work_dir/commands/crash_files_${prefix}.txt" 2>&1
        while IFS= read -r source_file; do
            relative=${source_file#"$source_dir"/}
            target="$work_dir/crashes/$prefix/$relative"
            mkdir -p "$(dirname "$target")" || exit 1
            cp -p "$source_file" "$target" 2>/dev/null || printf 'copy failed: %s\n' "$source_file" >>"$work_dir/commands/status.txt"
        done <"$work_dir/commands/crash_files_${prefix}.txt"
    fi
done

( cd "$output_dir" && tar -czf "$archive" "$(basename "$work_dir")" ) || exit 1
rm -rf "$work_dir"
printf '%s\n' "$archive"
