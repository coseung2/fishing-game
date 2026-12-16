"""Pure contract tests. These never launch a process or claim live Windows QA."""
import importlib.util
import os
import pathlib
import struct
import sys
import tempfile
import unittest

here = pathlib.Path(__file__).resolve().parent


def local(name):
    spec = importlib.util.spec_from_file_location(name, here / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


gate = local("windows_session_lock_replay")
watch = local("windows_lock_directory_watch")


def record(name, action, last=False):
    body = name.encode("utf-16-le")
    length = 12 + len(body)
    padded = (length + 3) & ~3
    return struct.pack("<III", 0 if last else padded, action, len(body)) + body + bytes(padded - length)


class LockContracts(unittest.TestCase):
    def test_admission_pending_partial_log_and_known_sequences(self):
        start = gate.ADMISSION
        begin = gate.READER + "BEGIN\n"
        self.assertEqual(gate.admission("Godot 4.6.1\n"), (None, False))
        self.assertEqual(gate.admission(start + "ACQU"), (None, False))
        self.assertEqual(gate.admission(start + "ACQUIRED\r\n"), ("ACQUIRED", False))
        self.assertEqual(gate.admission(start + "ACQUIRED\r\n" + begin), ("ACQUIRED", True))
        self.assertEqual(gate.admission(start + "BUSY\n"), ("BUSY", False))
        self.assertEqual(gate.admission(start + "UNAVAILABLE\n"), ("UNAVAILABLE", False))

    def test_no_duplicate_reverse_or_blocked_reader_evidence(self):
        start = gate.ADMISSION
        begin = gate.READER + "BEGIN\n"
        for log in (begin, begin + start + "ACQUIRED\n", start + "BUSY\n" + begin,
                    start + "UNAVAILABLE\n" + begin,
                    start + "ACQUIRED\n" + begin + begin, start + "UNTRUSTED\n",
                    start + "BUSY\n" + start + "ACQUIRED\n"):
            with self.subTest(log=log), self.assertRaises(gate.ContractFailure):
                gate.admission(log)

    def test_only_two_decided_processes_exactly_one_acquired(self):
        won, blocked = ("ACQUIRED", True), ("BUSY", False)
        self.assertEqual(gate.single_owner([won, blocked]), 0)
        self.assertEqual(gate.single_owner([blocked, won]), 1)
        for vals in ([won, won], [blocked, blocked], [won], [won, ("ACQUIRED", False)],
                     [won, ("UNAVAILABLE", False)], [won, blocked, blocked]):
            with self.subTest(vals=vals), self.assertRaises(gate.ContractFailure):
                gate.single_owner(vals)

    def test_no_journal_primary_backup_tmp_archive_or_reserved_marker_confusion(self):
        base = gate.JOURNAL_NAME
        events = [("added", base), ("modified", base + ".bak"), ("removed", base + ".tmp"),
                  ("modified", base + ".corrupt-123.tmp"), ("added", base + gate.LOCK_SUFFIX),
                  ("removed", ".native-lock-nonjournal-proof.start"), ("added", "godot.log")]
        self.assertEqual(gate.changes_in_journal(events), events[:4])
        self.assertTrue(gate.journal_name((base + ".bak.tmp").upper()))

    def test_snapshots_detect_absence_identity_and_same_content_touch(self):
        with tempfile.TemporaryDirectory() as root:
            d = pathlib.Path(root)
            path = d / gate.JOURNAL_NAME
            self.assertEqual(gate.journal_snapshot(path), {})
            marker = path.with_name(path.name + gate.LOCK_SUFFIX)
            marker.touch()
            self.assertEqual(gate.journal_snapshot(path), {})
            path.write_text("[]")
            bak = path.with_name(path.name + ".bak")
            bak.write_text("[]")
            original = gate.journal_snapshot(path)
            self.assertEqual(set(original), {path.name, bak.name})
            self.assertEqual(gate.journal_snapshot(path), original)
            old = bak.stat()
            os.utime(bak, ns=(old.st_atime_ns, old.st_mtime_ns - 4_000_000_000))
            touched = gate.journal_snapshot(path)
            self.assertNotEqual(touched, original)
            self.assertEqual(touched[bak.name]["sha256"], original[bak.name]["sha256"])
            bak.unlink()
            self.assertEqual(set(gate.journal_snapshot(path)), {path.name})
            path.with_name(path.name + ".tmp").mkdir()
            with self.assertRaises(gate.ContractFailure):
                gate.journal_snapshot(path)

    def test_notifications_cover_renames_and_transient_changes(self):
        file = gate.JOURNAL_NAME + ".tmp"
        final = gate.JOURNAL_NAME + ".bak"
        blob = record(file, 1) + record(file, 3) + record(file, 4) + record(final, 5, True)
        expected = [("added", file), ("modified", file), ("renamed-from", file), ("renamed-to", final)]
        self.assertEqual(watch.decode_notifications(blob), expected)
        self.assertEqual(gate.changes_in_journal(expected), expected)
        self.assertEqual(watch.decode_notifications(record("산빛", 2, True)), [("removed", "산빛")])

    def test_notifications_fail_on_overflow_malformed_or_nonlocal_events(self):
        good = record("one", 1, True)
        for blob in (b"", good[:10], good[:-3], good + b"\0" * 8, record("a/../b", 2, True),
                     record("b", 6, True), struct.pack("<III", 14, 1, 2) + b"x\0" + good,
                     struct.pack("<III", 40, 1, 5) + b"h\0" + good):
            with self.subTest(blob=blob), self.assertRaises((ValueError, UnicodeError)):
                watch.decode_notifications(blob)

    def test_marker_requires_single_regular_zero_byte_stable_identity(self):
        info = watch._HandleInfo()
        info.attributes, info.links, info.volume = 0x80, 1, 12
        info.index_high, info.index_low = 25, 37
        self.assertEqual(watch.marker_identity(info), (12, 25, 37, 0, 0, 0, 0))
        for field, bad in (("attributes", 0x10), ("attributes", 0x400), ("links", 2), ("size_low", 2),
                           ("size_high", 4)):
            old = getattr(info, field)
            with self.subTest(field=field, bad=bad), self.assertRaises(RuntimeError):
                setattr(info, field, bad)
                watch.marker_identity(info)
            setattr(info, field, old)
        info.index_high = info.index_low = 0
        with self.assertRaises(RuntimeError):
            watch.marker_identity(info)

    def test_deadline_and_old_build_result_are_not_success(self):
        self.assertNotEqual(gate.KNOWN_UNPROTECTED, 0)
        self.assertNotEqual(gate.KNOWN_UNPROTECTED, 1)


if __name__ == "__main__":
    unittest.main()
