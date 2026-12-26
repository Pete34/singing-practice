"""Unit tests for pitch smoothing and note segmentation. No models required."""

from __future__ import annotations

import unittest

import numpy as np

from prep.pitch import segment_notes, smooth_pitch


class PitchTests(unittest.TestCase):
    def test_smooth_fills_brief_gap_and_drops_blip(self) -> None:
        midi = np.array(
            [60, 60, 60, np.nan, 60, 60, np.nan, np.nan, np.nan, 72, np.nan, 64, 64, 64, 64],
            dtype=np.float64,
        )
        confidence = np.where(np.isfinite(midi), 0.9, 0.0)
        smoothed, _ = smooth_pitch(midi, confidence, hop_seconds=0.01)
        self.assertTrue(np.isfinite(smoothed[3]))
        self.assertAlmostEqual(float(smoothed[3]), 60.0)
        self.assertFalse(np.isfinite(smoothed[9]))
        self.assertFalse(np.isfinite(smoothed[7]))

    def test_segment_notes_groups_stable_pitch(self) -> None:
        midi = np.array([60.1] * 12 + [np.nan] * 4 + [64.0] * 12, dtype=np.float64)
        confidence = np.where(np.isfinite(midi), 0.8, 0.0)
        notes = segment_notes(midi, confidence, hop_seconds=0.01)
        self.assertEqual(len(notes), 2)
        self.assertEqual(notes[0]["midi"], 60)
        self.assertEqual(notes[1]["midi"], 64)
        self.assertGreaterEqual(notes[0]["end"], notes[0]["start"])
        self.assertIn("confidence", notes[0])


if __name__ == "__main__":
    unittest.main()
