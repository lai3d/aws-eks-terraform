# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Two Terraform root modules for a basic Amazon EKS cluster, written with plain `aws_*` resources (deliberately no `terraform-aws-modules`, to mirror the sibling repos `azure-aks-terraform` and `gcp-gke-terraform`). AWS provider `~> 6.0`.

- `bootstrap/` — S3 state bucket. Local state, `prevent_destroy`. Never manage the bucket from `terraform/`.
- `terraform/` — VPC, IAM, EKS, node group, add-ons. S3 backend (partial config; `bucket`/`region` in gitignored `terraform/backend.hcl`), native locking via `use_lockfile` (needs Terraform >= 1.10).

## Commands

```bash
terraform fmt -recursive                                  # CI runs fmt -check -recursive -diff from the repo root
(cd bootstrap && terraform init -backend=false && terraform validate)
(cd terraform && terraform init -backend=false && terraform validate)

# Real deploy (AWS credentials required)
(cd bootstrap && terraform apply && terraform output -raw backend_hcl > ../terraform/backend.hcl)
cd terraform && terraform init -backend-config=backend.hcl && terraform plan -out tfplan && terraform apply tfplan
$(terraform output -raw get_credentials_command)
```

CI (`.github/workflows/terraform.yml`): `fmt` job + `validate` matrix over both directories. Nothing in CI talks to AWS.

## Architecture notes

- **Add-on ordering matters.** `bootstrap_self_managed_addons = false`, so the cluster starts with no CNI/kube-proxy/CoreDNS. `eks-pod-identity-agent`, `vpc-cni`, `kube-proxy` are created *before* the node group (nodes can't become Ready without the CNI); `coredns`, `metrics-server`, `aws-ebs-csi-driver`, `amazon-cloudwatch-observability` *after* it (their Deployments need nodes, otherwise the add-on sits DEGRADED and Terraform times out). Keep these `depends_on` edges when adding add-ons.
- **Pod Identity, not node-role permissions.** `local.pod_identity_roles` in `iam.tf` maps add-on name → managed policy; each gets a role trusted by `pods.eks.amazonaws.com`, wired through `pod_identity_association` on the add-on. The node role only has worker/ECR-pull/SSM policies. VPC CNI's role must exist before nodes, hence `vpc_cni` depends on `pod_identity_agent`.
- **Add-on versions are omitted** so EKS picks the default for the cluster version. Verify config keys against `aws eks describe-addon-configuration` before adding `configuration_values`.
- **Networking:** public `/24`s (tagged `kubernetes.io/role/elb`) and private `/20`s (`internal-elb`), sized large because VPC CNI gives pods VPC IPs. Single NAT gateway. Service CIDR `172.20.0.0/16`.
- **Auth:** `authentication_mode = "API"` — access entries only; the applying identity gets admin via `bootstrap_cluster_creator_admin_permissions`, others via `admin_principal_arns`.
- Node group `desired_size` is in `ignore_changes`; nothing autoscales it (no Cluster Autoscaler/Karpenter).
- **Teardown:** LoadBalancer Services / PVCs create AWS resources outside Terraform; they must be deleted before `terraform destroy` or VPC deletion fails.

## Conventions

- Docs are English by default with a Simplified Chinese twin (`README.md` ↔ `README.zh-CN.md`, `docs/*.md` ↔ `docs/*.zh-CN.md`), cross-linked by a language switcher on line 3. Update both.
- New user-facing variables go into `terraform/terraform.tfvars.example` and both READMEs' variable tables.
- Repo is public: never commit account IDs, bucket names, `backend.hcl`, state or plan files.
