#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 environments/verify.py
for env in dev qa prod; do
  terraform test -test-directory=environment-tests -var-file="environments/$env.tfvars.json"
done
echo 'PASS: all three environment-specific private EKS mock plans'
