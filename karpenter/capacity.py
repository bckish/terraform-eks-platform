"""Offline two-resource capacity planner; no Kubernetes or AWS API calls."""
import argparse
import json
from pathlib import Path


def positive(value):
    return type(value) is int and value > 0


def plan(workloads, catalog, max_cpu, max_memory):
    if not positive(max_cpu) or not positive(max_memory) or not catalog:
        raise ValueError("invalid limits or empty catalog")
    for item in workloads + catalog:
        if not isinstance(item.get("name"), str) or not all(positive(item.get(key)) for key in ("cpu_m", "memory_mib")):
            raise ValueError("name and positive integer resource requests required")
    if len({item["name"] for item in workloads}) != len(workloads) or len({item["name"] for item in catalog}) != len(catalog):
        raise ValueError("duplicate names")
    nodes, pending = [], []
    for pod in sorted(workloads, key=lambda item: (-item["cpu_m"], -item["memory_mib"], item["name"])):
        target = next((node for node in nodes if node["remaining_cpu"] >= pod["cpu_m"] and node["remaining_memory"] >= pod["memory_mib"]), None)
        if target is None:
            used_cpu = sum(node["cpu_m"] for node in nodes)
            used_memory = sum(node["memory_mib"] for node in nodes)
            options = [item for item in catalog if pod["cpu_m"] <= item["cpu_m"] <= max_cpu - used_cpu and pod["memory_mib"] <= item["memory_mib"] <= max_memory - used_memory]
            if not options:
                pending.append(pod["name"])
                continue
            choice = min(options, key=lambda item: (item["cpu_m"], item["memory_mib"], item["name"]))
            target = {**choice, "id": len(nodes)+1, "remaining_cpu": choice["cpu_m"], "remaining_memory": choice["memory_mib"], "pods": []}
            nodes.append(target)
        target["remaining_cpu"] -= pod["cpu_m"]
        target["remaining_memory"] -= pod["memory_mib"]
        target["pods"].append(pod["name"])
    return {"nodes": nodes, "pending": pending, "allocated_cpu_m": sum(n["cpu_m"] for n in nodes), "allocated_memory_mib": sum(n["memory_mib"] for n in nodes), "mode": "offline-advisory"}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fixture", type=Path)
    args = parser.parse_args()
    print(json.dumps(plan(**json.loads(args.fixture.read_text())), indent=2))
