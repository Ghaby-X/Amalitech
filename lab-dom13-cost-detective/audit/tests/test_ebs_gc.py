"""Unit tests for the EBS garbage collector's selection rules (no AWS calls)."""

import sys
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from ebs_gc import parse_tags, select_candidates  # noqa: E402

NOW = datetime(2026, 12, 1, 12, 0, tzinfo=timezone.utc)


def volume(vid, age_hours=48, tags=None, state="available", attachments=None):
    return {
        "VolumeId": vid,
        "Size": 10,
        "VolumeType": "gp3",
        "State": state,
        "Attachments": attachments or [],
        "CreateTime": NOW - timedelta(hours=age_hours),
        "Tags": [{"Key": k, "Value": v} for k, v in (tags or {}).items()],
    }


def ids(items):
    return [i["VolumeId"] for i in items]


class SelectCandidates(unittest.TestCase):
    def test_old_unattached_volume_is_selected(self):
        delete, skip = select_candidates([volume("vol-a")], NOW, 24)
        self.assertEqual(ids(delete), ["vol-a"])
        self.assertEqual(skip, [])

    def test_young_volume_is_skipped(self):
        delete, skip = select_candidates([volume("vol-a", age_hours=2)], NOW, 24)
        self.assertEqual(delete, [])
        self.assertIn("younger", skip[0]["Reason"])

    def test_protected_volume_is_never_selected(self):
        vols = [volume("vol-a", tags={"DoNotDelete": "true"}), volume("vol-b", tags={"DoNotDelete": "TRUE"})]
        delete, skip = select_candidates(vols, NOW, 0)
        self.assertEqual(delete, [])
        self.assertEqual(len(skip), 2)

    def test_scope_limits_selection(self):
        vols = [volume("vol-mine", tags={"Project": "lab"}), volume("vol-other", tags={"Project": "other"}), volume("vol-untagged")]
        delete, skip = select_candidates(vols, NOW, 0, scope_tags={"Project": "lab"})
        self.assertEqual(ids(delete), ["vol-mine"])
        self.assertEqual(sorted(ids(skip)), ["vol-other", "vol-untagged"])

    def test_attached_volume_is_skipped(self):
        vols = [volume("vol-a", state="in-use", attachments=[{"InstanceId": "i-1"}])]
        delete, skip = select_candidates(vols, NOW, 0)
        self.assertEqual(delete, [])
        self.assertEqual(skip[0]["Reason"], "attached")


class ParseTags(unittest.TestCase):
    def test_pairs(self):
        self.assertEqual(parse_tags(["Project=lab", "Env=sandbox"]), {"Project": "lab", "Env": "sandbox"})

    def test_rejects_missing_value_separator(self):
        with self.assertRaises(ValueError):
            parse_tags(["Project"])


if __name__ == "__main__":
    unittest.main()
