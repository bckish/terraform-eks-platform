import json
import unittest
from pathlib import Path

from forecast import evaluate, forecast, recommend


class ForecastTests(unittest.TestCase):
    def setUp(self):
        self.fixture = json.loads((Path(__file__).parent / "forecast-fixture.json").read_text())

    def test_trend_and_backtest(self):
        report = recommend(self.fixture)
        self.assertEqual(report["predictions"]["checkout"]["replicas"], 6)
        self.assertEqual(report["predictions"]["ledger"]["replicas"], 3)
        self.assertEqual(report["predictions"]["checkout"]["backtest"]["absolute_error"], 0)
        self.assertEqual(report["predictions"]["checkout"]["backtest"]["naive_absolute_error"], 2)
        self.assertEqual(report["pending"], [])
        self.assertEqual(report["allocated_cpu_m"], 1000)

    def test_bounds_and_noise(self):
        self.assertEqual(forecast([1, 2, 3, 8], 3, 8), 8)
        self.assertEqual(forecast([8, 6, 4, 2], 3, 8), 1)
        self.assertEqual(forecast([3, 3, 6, 3], 1, 8), 3)

    def test_budget_and_invalid(self):
        self.fixture["max_cpu"] = 500
        self.assertEqual(len(recommend(self.fixture)["pending"]), 9)
        for history in ([1, 2], [1, True, 2, 3], [1, 2, 3, 99]):
            with self.assertRaises(ValueError):
                forecast(history, 1, 8)
        with self.assertRaises(ValueError):
            evaluate([1, 2, 3, 4], 8)
