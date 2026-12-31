#!/bin/sh
set -eu

repo=$(CDPATH= cd -P -- "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' 0
trap 'exit 130' INT
trap 'exit 143' TERM

for script in Bootstrap/audit.sh Bootstrap/download.sh Diagnostics/collect.sh; do
    sh -n "$repo/$script"
done

root="$tmp/root"
mkdir -p "$root/Library/dpkg" "$root/Library/PreferenceLoader/Preferences" \
    "$root/Applications/Installer.app"
cat > "$root/Library/dpkg/status" <<'STATUS'
Package: org.coolstar.sileo
Status: hold ok installed
Architecture: iphoneos-arm64
Version: 2.5.1
Description: Package manager
 Package: continuation-not-field

Package: com.example.incomplete
Status: install ok unpacked
Version: 1

Package: com.example.installed
Status: install ok installed
Version: 1
STATUS
touch "$root/Library/PreferenceLoader/Preferences/SnowBoard.plist"
sh "$repo/Bootstrap/audit.sh" "$root" > "$tmp/audit"
grep -F 'hold ok installed' "$tmp/audit"
grep -F 'com.example.incomplete' "$tmp/audit"
if grep -qE 'com.example.installed|continuation-not-field' "$tmp/audit"; then
    printf '%s\n' 'Unexpected package in audit report' >&2
    exit 1
fi
grep -F 'SnowBoard.plist' "$tmp/audit"
grep -F 'Info.plist missing' "$tmp/audit"

# Skip only collection of live logs. Keep the platform inventory and report packaging.
archive=$(DOPAMINE_SKIP_UNIFIED_LOG=1 sh "$repo/Diagnostics/collect.sh" "$tmp/output" "$root")
tar -xOf "$archive" report/commands/bootstrap.txt > "$tmp/archived-audit"
cmp "$tmp/audit" "$tmp/archived-audit"

if command -v zstd >/dev/null 2>&1; then
    mkdir "$tmp/tools" "$tmp/archives"
    printf '%s\n' 'old archive sentinel' > "$tmp/sentinel"
    cp "$tmp/sentinel" "$tmp/archives/bootstrap_1800.tar.zst"
    tar -cf "$tmp/wrong.tar" -C "$tmp" sentinel
    zstd -q -o "$tmp/wrong.tar.zst" "$tmp/wrong.tar"
    cat > "$tmp/tools/curl" <<'CURL'
#!/bin/sh
while [ "$#" -gt 1 ]; do
    if [ "$1" = --output ]; then
        cp "$DOWNLOAD_FIXTURE" "$2"
        exit $?
    fi
    shift
done
exit 2
CURL
    chmod +x "$tmp/tools/curl"
    if DOWNLOAD_FIXTURE="$tmp/wrong.tar.zst" PATH="$tmp/tools:$PATH" \
        sh "$repo/Bootstrap/download.sh" "$tmp/archives" > "$tmp/download" 2>&1; then
        printf '%s\n' 'Wrong archive was accepted' >&2
        exit 1
    fi
    grep -F 'Unexpected Procursus layout' "$tmp/download"
    cmp "$tmp/sentinel" "$tmp/archives/bootstrap_1800.tar.zst"
    test ! -e "$tmp/archives/bootstrap_1900.tar.zst"
else
    printf '%s\n' 'Download fixture skipped because zstd is unavailable'
fi

printf '%s\n' 'Bootstrap smoke test passed'
