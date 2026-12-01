"""Bounded offline workload forecast feeding the existing advisory capacity planner."""
import argparse
import json
from pathlib import Path

from capacity import plan


def forecast(samples, horizon, maximum):
    if (type(horizon) is not int or not 1 <= horizon <= 3 or type(maximum) is not int
            or not 1 <= maximum <= 30 or not isinstance(samples, list)
            or not 4 <= len(samples) <= 24
            or any(type(v) is not int or not 1 <= v <= maximum for v in samples)):
        raise ValueError("use 4–24 bounded integer replica samples, horizon 1–3, max 1–30")
    # Median of the last three changes is robust to a single noisy sample.
    recent = samples[-4:]
    shift = sorted(b-a for a, b in zip(recent, recent[1:]))[1]
    return max(1, min(maximum, samples[-1] + shift * horizon))


def evaluate(samples, maximum):
    if len(samples) < 6:
        raise ValueError("six or more samples required for backtest")
    errors = [abs(forecast(samples[:i], 1, maximum) - samples[i]) for i in range(4, len(samples))]
    baseline = [abs(samples[i-1] - samples[i]) for i in range(4, len(samples))]
    return {"points": len(errors), "absolute_error": sum(errors), "naive_absolute_error": sum(baseline)}


def recommend(fixture):
    horizon = fixture["horizon"]
    workloads = []
    predictions = {}
    for service in fixture["services"]:
        name = service["name"]
        if not isinstance(name, str) or name in predictions or not name.isalnum():
            raise ValueError("unique alphanumeric service names required")
        predicted = forecast(service["history"], horizon, service["max_replicas"])
        predictions[name] = {"replicas": predicted, "current": service["history"][-1],
                             "backtest": evaluate(service["history"], service["max_replicas"])}
        for i in range(predicted):
            workloads.append({"name": f"{name}-{i+1}", "cpu_m": service["cpu_m"],
                              "memory_mib": service["memory_mib"]})
    result = plan(workloads, fixture["catalog"], fixture["max_cpu"], fixture["max_memory"])
    result.update(predictions=predictions, horizon=horizon, mode="offline-advisory-no-cloud-actions")
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fixture", type=Path)
    args = parser.parse_args()
    print(json.dumps(recommend(json.loads(args.fixture.read_text())), indent=2))
