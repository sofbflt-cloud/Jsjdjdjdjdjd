#!/usr/bin/env python3
"""Regression tests for Android emulator smoke-test accessibility helpers."""
from __future__ import annotations

import sys
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from android_emulator_smoke import hierarchy_labels, hierarchy_matches  # noqa: E402


class AccessibilityHierarchyTests(unittest.TestCase):
    def setUp(self) -> None:
        self.root = ET.fromstring(
            '<hierarchy>'
            '<node text="Prayer timetable" content-desc="" />'
            '<node text="" content-desc="صلوات اليوم&#10;الإثنين 28 ديسمبر 2026" />'
            '<node text="" content-desc="الفجر&#10;الصلاة القادمة" />'
            '</hierarchy>'
        )

    def test_matches_visible_text(self) -> None:
        self.assertTrue(hierarchy_matches(self.root, ["Prayer timetable"]))

    def test_matches_flutter_accessibility_content_description(self) -> None:
        self.assertTrue(hierarchy_matches(self.root, ["صلوات اليوم"]))
        self.assertTrue(hierarchy_matches(self.root, ["الفجر"]))

    def test_reports_text_and_accessibility_descriptions(self) -> None:
        labels = hierarchy_labels(self.root)
        self.assertIn("Prayer timetable", labels)
        self.assertTrue(any(label.startswith("صلوات اليوم") for label in labels))
        self.assertTrue(any(label.startswith("الفجر") for label in labels))

    def test_unrelated_screen_does_not_match_dashboard(self) -> None:
        self.assertFalse(
            hierarchy_matches(self.root, ["Continue", "Dashboard not present"])
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
