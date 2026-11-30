#!/usr/bin/env bash
# Blue/green local replacement rehearsal, not an in-place kubeadm or EKS upgrade.
set -euo pipefail
cd "$(dirname "$0")"
[[ -z ${DOCKER_HOST:-} || $DOCKER_HOST == unix://* ]]
[[ $(docker context inspect --format '{{.Endpoints.docker.Host}}') == unix://* ]]
tmp=$(mktemp -d)
prefix="upgrade-$(date +%s)-$$"
old="$prefix-old"
new="$prefix-new"
old_image=kindest/node:v1.34.3@sha256:08497ee19eace7b4b5348db5c6a1591d7752b164530a36f855cb0f2bdcbadd48
new_image=kindest/node:v1.35.0@sha256:452d707d4862f52530247495d180205e029056831160e22870e37e3f6c1ac31f
cleanup(){
  kind delete cluster --name "$new" --kubeconfig "$tmp/new.cfg" || true
  kind delete cluster --name "$old" --kubeconfig "$tmp/old.cfg" || true
  rm -rf "$tmp"
}
trap cleanup EXIT
k(){ local env=$1; shift; kubectl --kubeconfig "$tmp/$env.cfg" "$@"; }
create(){
  local env=$1 name=$2 image=$3
  kind create cluster --name "$name" --image "$image" --kubeconfig "$tmp/$env.cfg" --wait 120s
  [[ $(k "$env" config current-context) == "kind-$name" ]]
  [[ $(k "$env" config view --minify -o jsonpath='{.clusters[0].cluster.server}') == https://127.0.0.1:* ]]
  k "$env" wait --for=condition=Ready nodes --all --timeout=120s
  k "$env" create namespace upgrade-lab
  k "$env" label namespace upgrade-lab pod-security.kubernetes.io/enforce=restricted
  k "$env" -n upgrade-lab apply --server-side --dry-run=server -f workload.yaml
  k "$env" -n upgrade-lab apply -f workload.yaml
  k "$env" -n upgrade-lab rollout status deployment/state-reader --timeout=180s
  k "$env" -n upgrade-lab wait --for=jsonpath='{.status.phase}'=Bound pvc/state --timeout=120s
}
get(){ k "$1" -n upgrade-lab exec deployment/state-reader -- wget -qO- -T 5 http://state-reader:8080/index.html; }
version(){ k "$1" version -o json | python3 -c 'import json,sys; print(json.load(sys.stdin)["serverVersion"]["gitVersion"])'; }
create old "$old" "$old_image"
test "$(version old)" = v1.34.3
printf 'synthetic upgrade record %s\n' "$prefix" | k old -n upgrade-lab exec -i deployment/state-reader -- sh -c 'cat > /data/index.html'
get old > "$tmp/snapshot"
test -s "$tmp/snapshot"
create new "$new" "$new_image"
test "$(version new)" = v1.35.0
k new -n upgrade-lab exec -i deployment/state-reader -- sh -c 'cat > /data/index.html' < "$tmp/snapshot"
get new > "$tmp/restored"
cmp "$tmp/snapshot" "$tmp/restored"
# Recreate the target workload and verify persistent state is still served.
k new -n upgrade-lab rollout restart deployment/state-reader
k new -n upgrade-lab rollout status deployment/state-reader --timeout=180s
get new > "$tmp/restarted"
cmp "$tmp/snapshot" "$tmp/restarted"
# Source remains intact as a pre-write rollback option.
get old > "$tmp/source-still-ready"
cmp "$tmp/snapshot" "$tmp/source-still-ready"
echo 'PASS: Kubernetes v1.34.3 -> v1.35.0 replacement rehearsal: API validation, persistent-state transfer, target restart and unchanged source rollback option'
