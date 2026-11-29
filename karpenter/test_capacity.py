import json
import unittest
from pathlib import Path
from capacity import plan


class CapacityTests(unittest.TestCase):
    def setUp(self):
        self.fixture = json.loads((Path(__file__).parent / "fixture.json").read_text())

    def test_limits_and_unplaced(self):
        result = plan(**self.fixture)
        self.assertEqual(result["pending"], ["oversized"])
        self.assertLessEqual(result["allocated_cpu_m"], self.fixture["max_cpu"])
        self.assertLessEqual(result["allocated_memory_mib"], self.fixture["max_memory"])
        self.assertEqual({p for n in result["nodes"] for p in n["pods"]}, {"checkout", "ledger", "fraud", "notification"})
        self.assertTrue(all(n["remaining_cpu"] >= 0 and n["remaining_memory"] >= 0 for n in result["nodes"]))

    def test_budget(self):
        self.fixture["max_cpu"] = 2000
        result = plan(**self.fixture)
        self.assertEqual(len(result["nodes"]), 1)
        self.assertIn("ledger", result["pending"])

    def test_invalid(self):
        self.fixture["workloads"][0]["cpu_m"] = -1
        with self.assertRaises(ValueError):
            plan(**self.fixture)
