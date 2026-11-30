# Terraform EKS Control Plane | Local Mocked Validation

An independent reusable Terraform module for a private Amazon EKS control plane, with an IAM service role, AWS-managed control-plane policy, control-plane logs and environment tags. It uses separate names for `dev`, `qa` and `prod`; account and network isolation are the operator's responsibility.

```mermaid
flowchart LR
  Env[Environment inputs] --> T[Terraform root]
  T --> M[Control-plane module]
  M --> I[IAM role and policy]
  M --> C[Private EKS control plane]
  M --> L[Control-plane logs]
```

## Local checks (no AWS credentials required)

Requires Terraform 1.7 or newer; CI uses 1.14.8.

```bash
terraform fmt -check -recursive
terraform init -backend=false -input=false
terraform validate
terraform test
```

The test suite uses only a mocked AWS provider and plan commands. It checks environment naming, private-only access, rejection of unsupported environments and insufficient distinct subnets. The provider lock selects AWS 5.100.0.

## Cloud limitations

The module does not create VPCs/subnets, compute nodes, workloads, remote state, IAM access entries or disaster recovery. An actual EKS apply can incur charges even without worker nodes. Before a separately approved deployment, supply existing private subnets in distinct availability zones, review AWS version support, state isolation, access and costs, and inspect a real plan. No apply is included in CI.

Verified 26 November 2026: formatting, validation and all three mocked plan tests passed locally. No AWS resources were created.

## Karpenter schema-only capacity lab

```bash
kind create cluster --name karpenter-schema --image kindest/node:v1.34.3 --kubeconfig ./karpenter-schema.kubeconfig
bash karpenter/verify.sh ./karpenter-schema.kubeconfig
kind delete cluster --name karpenter-schema --kubeconfig ./karpenter-schema.kubeconfig
```

The script installs only official Karpenter v1.14.1 CRDs into a disposable local cluster. It server-side dry-runs a synthetic NodePool with CPU/memory limits, restricted instance types and a one-node disruption budget, and a synthetic EC2NodeClass with no public IP, required IMDSv2 and encrypted gp3 storage. It verifies server rejection of an invalid consolidation policy and ensures no NodePool or NodeClass objects persist. The names and AMI alias are illustrative schema inputs, not validated AWS resources.

Verified 29 November 2026: both valid manifests were admitted in server dry-run, the invalid fixture was rejected, and no custom objects persisted. No controller was installed and no nodes were provisioned. This is schema and guardrail validation, not capacity simulation, real scheduling, IAM or live EC2 pricing. See [Karpenter NodeClasses](https://karpenter.sh/docs/concepts/nodeclasses/).

### Offline capacity simulation

```bash
python3 -W error -m unittest discover -s karpenter -v
python3 karpenter/capacity.py karpenter/fixture.json
```

The illustrative first-fit decreasing planner places synthetic pod CPU/memory requests on a fictional node catalog, chooses the smallest feasible node, enforces aggregate limits and leaves infeasible workloads pending. It uses no pricing, scheduler API or AWS calls and does not reproduce the Karpenter algorithm.

Verified 29 November 2026: all three tests passed. Four workloads fit into three fictional nodes (6000 millicores / 12288 MiB capacity); an oversized workload remained pending. Reducing the CPU budget left additional workloads pending without exceeding limits.
## Separate dev, QA and prod fixtures

```bash
terraform init -backend=false -input=false
bash environments/verify.sh
```

The three explicitly synthetic JSON input files use six distinct fictional subnet identifiers. Each file drives a separate `terraform test` run using only the mocked AWS provider; the test asserts a distinct environment-specific cluster name, private-only endpoint and two distinct inputs. Verified 30 November 2026: all three environment mock plans passed and all six fixture IDs were distinct. These are not deployable account or subnet references. Actual AWS account isolation, remote state, private routing and availability-zone verification require a separately approved deployment design.
