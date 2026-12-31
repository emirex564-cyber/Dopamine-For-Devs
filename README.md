# Dopamine bootstrap stability work

This repository contains bootstrap-only changes for [chpeagle7/Dopamine-Terminus](https://github.com/chpeagle7/Dopamine-Terminus), based on commit `93cf75da3b25b46dad0a7cdd8fe84e83f05a2a58` on branch `3.x`. It contains no exploit or bypass changes.

## Changes

- `patches/bootstrap-stability.patch` rejects a truncated ZSTD archive, removes the temporary tar after extraction, reports marker and cleanup failures, and checks that the bundled archive exists before removing an invalid bootstrap.
- The package status lookup now requires the exact package identifier and `install ok installed` state. This prevents partially removed packages or similarly named packages from being mistaken for installed dependencies.
- `Diagnostics/collect.sh` gathers local crash and panic reports, recent system logs, package status, and rootless app and preference bundle listings into a private tarball. It makes no device changes besides writing that tarball.

## Device diagnostics

Run `Diagnostics/collect.sh /var/mobile/Documents` on the jailbroken device as root. The archive path is printed at the end. The archive can contain private device and app data; review it before sharing.

The current evidence does not identify the cause of a two-minute kernel panic, a missing SnowBoard preference pane, or launch failures in TrollStore Lite and Installer 5.2. Device panic and crash logs plus package versions are required to establish those causes.

## Verification

- The ZSTD decompressor was compiled with macOS Foundation and libzstd. A complete fixture decompressed byte-for-byte, while a truncated fixture returned an error and left no output tar.
- `sh -n Diagnostics/collect.sh` and `git diff --check` passed.
- An iOS app build and on-device validation were unavailable because this machine has no full Xcode installation and no connected iPhone.
