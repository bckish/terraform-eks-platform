"""Check distinct synthetic environments without touching an AWS account."""
import json
from pathlib import Path

root = Path(__file__).parent
seen = set()
for name in ("dev", "qa", "prod"):
    fixture = json.loads((root / f"{name}.tfvars.json").read_text())
    assert fixture["environment"] == name and fixture["region"] == "eu-central-1"
    subnets = set(fixture["subnet_ids"])
    assert len(subnets) == 2 and not seen.intersection(subnets)
    assert all(subnet.startswith("subnet-000000000000000") for subnet in subnets)
    seen.update(subnets)
assert len(seen) == 6
print("PASS: dev, QA and prod fixtures use six distinct intentionally fictional subnet IDs")
