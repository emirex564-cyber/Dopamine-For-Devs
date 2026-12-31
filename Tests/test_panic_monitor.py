import contextlib
import io
import tempfile
import unittest
from pathlib import Path
from subprocess import CompletedProcess
from unittest.mock import patch

from Diagnostics import panic_monitor

PHONE = "00008030-0002399A36C0802E"
OTHER_PHONE = "00008030-0002399A36C0902E"


class PanicMonitorTest(unittest.TestCase):
    def test_copies_matching_device_and_deduplicates(self):
        with tempfile.TemporaryDirectory() as directory:
            store = Path(directory)

            def usb(args, timeout=15):
                if args[0] == "list":
                    return CompletedProcess(args, 0, PHONE + "\n" + OTHER_PHONE, "")
                if args[0] == "info":
                    product = "iPhone12,1" if args[2] == PHONE else "iPhone15,2"
                    return CompletedProcess(args, 0, product + "\n", "")
                self.assertEqual(args[:-1], ["crashes", "-u", PHONE, "-k", "-f", "panic-"])
                scratch = Path(args[-1])
                (scratch / "panic-full-fixture.ips").write_text("synthetic panic report")
                (scratch / "panic-link.ips").symlink_to(scratch / "panic-full-fixture.ips")
                return CompletedProcess(args, 0, "", "")

            with patch.object(panic_monitor, "run_command", usb), contextlib.redirect_stdout(io.StringIO()):
                panic_monitor.collect(store, None, "list", "info", "crashes")
                panic_monitor.collect(store, None, "list", "info", "crashes")

            reports = list((store / "PanicReports" / PHONE).iterdir())
            self.assertEqual(len(reports), 1)
            self.assertEqual(reports[0].read_text(), "synthetic panic report")


if __name__ == "__main__":
    unittest.main()
