#!/bin/sh
# Download and validate the upstream package archives before publishing them locally.
set -eu
umask 077

output=${1:-.}
if [ "$#" -gt 1 ]; then
    printf 'Usage: sh %s [output-directory]\n' "$0" >&2
    exit 2
fi
case "$output" in
    /*) ;;
    *) output="$(pwd)/$output" ;;
esac
script_dir=$(CDPATH= cd -P -- "$(dirname "$0")" && pwd -P)
decoder="$script_dir/../build/bootstrap-decode"
if [ ! -x "$decoder" ]; then
    printf '%s\n' 'Build the archive decoder with make bootstrap first.' >&2
    exit 1
fi
for tool in curl tar mktemp awk; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        printf 'Required command missing: %s\n' "$tool" >&2
        exit 1
    fi
done
mkdir -p "$output"
staging=$(mktemp -d "$output/.bootstrap-download.XXXXXXXX")
trap 'rm -rf "$staging"' 0
trap 'exit 130' INT
trap 'exit 143' TERM

for version in 1800 1900; do
    filename="bootstrap_$version.tar.zst"
    url="https://apt.procurs.us/bootstraps/$version/bootstrap-iphoneos-arm64.tar.zst"
    printf 'Downloading %s\n' "$filename"
    curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        --connect-timeout 15 --max-time 180 --retry 2 --retry-max-time 240 \
        --output "$staging/$filename" "$url"
    "$decoder" "$staging/$filename" "$staging/bootstrap.tar"
    tar -tf "$staging/bootstrap.tar" > "$staging/entries"
    if ! awk '
        { sub(/^\.\//, "") }
        $0 == "var/jb/usr/bin/dpkg" { dpkg = 1 }
        $0 == "var/jb/Library/dpkg/status" { status = 1 }
        END { exit !(dpkg && status) }
    ' "$staging/entries"; then
        printf 'Unexpected Procursus layout: %s\n' "$filename" >&2
        exit 1
    fi
    rm "$staging/bootstrap.tar"
done

for version in 1800 1900; do
    filename="bootstrap_$version.tar.zst"
    if [ -d "$output/$filename" ]; then
        printf 'Output is a directory: %s\n' "$output/$filename" >&2
        exit 1
    fi
done
for version in 1800 1900; do
    filename="bootstrap_$version.tar.zst"
    mv -f "$staging/$filename" "$output/$filename"
done
