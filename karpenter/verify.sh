#!/usr/bin/env bash
set -euo pipefail
[[ $# == 1 ]] || { echo 'Usage: bash karpenter/verify.sh LOCAL_KIND_KUBECONFIG' >&2; exit 2; }
cfg=$1
context=$(kubectl --kubeconfig "$cfg" config current-context)
server=$(kubectl --kubeconfig "$cfg" config view --minify -o jsonpath='{.clusters[0].cluster.server}')
[[ $context == kind-* && $server == https://127.0.0.1:* ]] || { echo 'Use disposable local Kind only' >&2; exit 2; }
k(){ kubectl --kubeconfig "$cfg" "$@"; }
root=$(cd "$(dirname "$0")" && pwd)
base=https://raw.githubusercontent.com/aws/karpenter-provider-aws/v1.14.1/pkg/apis/crds
k apply --server-side -f "$base/karpenter.sh_nodepools.yaml" -f "$base/karpenter.k8s.aws_ec2nodeclasses.yaml"
k wait --for=condition=Established crd/nodepools.karpenter.sh crd/ec2nodeclasses.karpenter.k8s.aws --timeout=90s
k create --dry-run=server -f "$root/nodeclass.yaml" -o json | python3 -c 'import json,sys; s=json.load(sys.stdin)["spec"]; assert s["associatePublicIPAddress"] is False and s["metadataOptions"]["httpTokens"]=="required" and s["blockDeviceMappings"][0]["ebs"]["encrypted"] is True'
k create --dry-run=server -f "$root/nodepool.yaml" -o json | python3 -c 'import json,sys; s=json.load(sys.stdin)["spec"]; assert s["limits"]=={"cpu":"16","memory":"64Gi"} and s["disruption"]["budgets"][0]["nodes"]=="1"'
if sed 's/WhenEmpty/NotAConsolidationPolicy/' "$root/nodepool.yaml" | k create --dry-run=server -f - >/dev/null 2>&1; then echo 'Unexpected invalid policy admission' >&2; exit 1; fi
test -z "$(k get nodepools.karpenter.sh -o name)"
test -z "$(k get ec2nodeclasses.karpenter.k8s.aws -o name)"
echo 'PASS: official Karpenter CRDs admitted bounded and private synthetic fixtures, rejected invalid policy; no resources persisted'
