#!/usr/bin/env python3
"""Copy panic reports from a paired iPhone 11 to this Mac."""
import argparse
import hashlib
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

LABEL = "com.dopamine-for-devs.panic-monitor"
STORE = Path.home() / "Library" / "Application Support" / "DopamineForDevs"
AGENT = Path.home() / "Library" / "LaunchAgents" / (LABEL + ".plist")
UDID_PATTERN = re.compile(r"[A-Fa-f0-9-]{16,64}")
TOOLS = ("idevice_id", "ideviceinfo", "idevicecrashreport")


def run_command(args, timeout=15):
    return subprocess.run(args, text=True, capture_output=True, timeout=timeout)


def device_ids(idevice_id, ideviceinfo):
    listing = run_command([idevice_id, "-l"])
    if listing.returncode:
        raise RuntimeError(listing.stderr.strip() or "USB device enumeration failed")
    matching = []
    for udid in sorted(set(listing.stdout.splitlines())):
        if not UDID_PATTERN.fullmatch(udid):
            continue
        product = run_command([ideviceinfo, "-u", udid, "-k", "ProductType"])
        if product.returncode == 0 and product.stdout.strip() == "iPhone12,1":
            matching.append(udid)
    return matching


def fingerprint(path):
    digest = hashlib.sha256()
    with path.open("rb") as read:
        for chunk in iter(lambda: read.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()[:20]


def collect(store, selected_udid, idevice_id, ideviceinfo, crashreport):
    matching = device_ids(idevice_id, ideviceinfo)
    if selected_udid:
        matching = [udid for udid in matching if udid == selected_udid]
    if len(matching) != 1:
        if len(matching) > 1:
            print("Multiple iPhone 11 devices found. Configure a specific UDID.", file=sys.stderr)
        return 0

    udid = matching[0]
    reports = store / "PanicReports" / udid
    reports.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".incoming-", dir=reports) as scratch:
        temporary = Path(scratch)
        copied = run_command([crashreport, "-u", udid, "-k", "-f", "panic-", scratch], timeout=55)
        if copied.returncode != 0:
            raise RuntimeError(copied.stderr.strip() or "Could not access iPhone crash reports")
        new_reports = 0
        for source in sorted(temporary.rglob("panic-*")):
            if source.is_symlink() or not source.is_file():
                continue
            name = f"{source.stem}-{fingerprint(source)}{source.suffix}"
            destination = reports / name
            try:
                os.link(source, destination)
            except FileExistsError:
                continue
            new_reports += 1
    if new_reports:
        print(f"Copied {new_reports} new panic report(s)")
    return 0


def replace_file(path, data, mode):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=".dopamine-", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(data)
            os.fchmod(stream.fileno(), mode)
        os.replace(temporary, path)
    finally:
        Path(temporary).unlink(missing_ok=True)


def configure(action, udid):
    if sys.platform != "darwin":
        raise RuntimeError("LaunchAgents require macOS")
    if os.getuid() == 0:
        raise RuntimeError("Run the monitor as the logged-in Mac user")
    launchctl = "/bin/launchctl"
    domain = f"gui/{os.getuid()}"
    target = f"{domain}/{LABEL}"
    if action == "status":
        return subprocess.run([launchctl, "print", target]).returncode
    loaded = run_command([launchctl, "print", target]).returncode == 0
    if action == "uninstall":
        if loaded:
            subprocess.run([launchctl, "bootout", target], check=True)
        AGENT.unlink(missing_ok=True)
        print(f"Monitor removed. Existing reports remain in {STORE / 'PanicReports'}")
        return 0

    tools = [shutil.which(tool) for tool in TOOLS]
    if not all(tools):
        missing = ", ".join(name for name, path in zip(TOOLS, tools) if not path)
        raise RuntimeError(f"Missing libimobiledevice tools: {missing}")
    subprocess.run([launchctl, "print", domain], check=True, stdout=subprocess.DEVNULL)
    STORE.mkdir(mode=0o700, parents=True, exist_ok=True)
    worker = STORE / "panic_monitor.py"
    args = [sys.executable, str(worker), "collect", "--store", str(STORE), "--tools", *tools]
    if udid:
        args.extend(["--udid", udid])
    config = {
        "Label": LABEL,
        "ProgramArguments": args,
        "RunAtLoad": True,
        "StartInterval": 120,
        "StandardErrorPath": str(STORE / "monitor.error.log"),
        "StandardOutPath": str(STORE / "monitor.log"),
        "Umask": 0o077,
    }
    replace_file(worker, Path(__file__).read_bytes(), 0o700)
    replace_file(AGENT, plistlib.dumps(config), 0o600)
    if loaded:
        subprocess.run([launchctl, "bootout", target], check=True)
    subprocess.run([launchctl, "bootstrap", domain, str(AGENT)], check=True)
    print(f"Monitor active. Panic reports are stored in {STORE / 'PanicReports'}")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    commands.add_parser("status")
    commands.add_parser("uninstall")
    commands.add_parser("install").add_argument("--udid")
    once = commands.add_parser("collect")
    once.add_argument("--udid")
    once.add_argument("--store", type=Path, default=STORE)
    once.add_argument("--tools", nargs=3, default=TOOLS)
    args = parser.parse_args()
    udid = getattr(args, "udid", None)
    if udid and not UDID_PATTERN.fullmatch(udid):
        parser.error("Invalid iPhone UDID")
    os.umask(0o077)
    try:
        if args.action == "collect":
            return collect(args.store, udid, *args.tools)
        return configure(args.action, udid)
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        print(error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
