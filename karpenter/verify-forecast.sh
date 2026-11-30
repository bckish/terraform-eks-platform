#!/usr/bin/env bash
set -euo pipefail
[[ $# == 1 ]] || { echo 'Usage: verify-forecast.sh LOCAL_KIND_KUBECONFIG' >&2; exit 2; }
cfg=$1
cd "$(dirname "$0")"
k(){ kubectl --kubeconfig "$cfg" "$@"; }
[[ $(k config current-context) == kind-* ]]
[[ $(k config view --minify -o jsonpath='{.clusters[0].cluster.server}') == https://127.0.0.1:* ]]
ns="forecast-lab-$(date +%s)-$$"
trap 'k delete namespace "$ns" --ignore-not-found --wait=false >/dev/null 2>&1 || true' EXIT
report=$(python3 forecast.py forecast-fixture.json)
printf '%s' "$report" | python3 -c 'import json,sys; v=json.load(sys.stdin); assert not v["pending"] and v["allocated_cpu_m"] <= 2000 and v["allocated_memory_mib"] <= 4096'
k create namespace "$ns"
k label namespace "$ns" pod-security.kubernetes.io/enforce=restricted
k -n "$ns" apply -f - <<YAML
apiVersion: apps/v1
kind: Deployment
metadata: {name: checkout}
spec:
  replicas: 5
  selector: {matchLabels: {app: checkout}}
  template:
    metadata: {labels: {app: checkout}}
    spec:
      automountServiceAccountToken: false
      securityContext:
        runAsNonRoot: true
        runAsUser: 10001
        seccompProfile: {type: RuntimeDefault}
      containers:
        - name: fixture
          image: busybox:1.37
          command: [sleep, '900']
          resources:
            requests: {cpu: 100m, memory: 64Mi}
            limits: {cpu: 100m, memory: 64Mi}
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
            capabilities: {drop: [ALL]}
YAML
k -n "$ns" rollout status deployment/checkout --timeout=180s
wanted=$(printf '%s' "$report" | python3 -c 'import json,sys; print(json.load(sys.stdin)["predictions"]["checkout"]["replicas"])')
[[ $wanted == 6 ]]
k -n "$ns" scale deployment/checkout --replicas="$wanted"
k -n "$ns" rollout status deployment/checkout --timeout=180s
test "$(k -n "$ns" get deployment checkout -o jsonpath='{.status.readyReplicas}')" = "$wanted"
echo 'PASS: offline bounded prediction from 5 to 6 replicas, capacity budget satisfied, actual disposable local workload reached six Ready pods'
