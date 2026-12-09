# aws-eks-terraform

**English** | [简体中文](README.zh-CN.md)

[![terraform](https://github.com/lai3d/aws-eks-terraform/actions/workflows/terraform.yml/badge.svg)](https://github.com/lai3d/aws-eks-terraform/actions/workflows/terraform.yml)

Terraform config for a basic Amazon EKS cluster, written with plain `aws_*` resources (no community modules) so every piece is visible:

- VPC across 3 AZs: public subnets for load balancers, private subnets for nodes, one NAT gateway
- EKS with **access entries** (`authentication_mode = "API"`, no `aws-auth` ConfigMap) and `upgrade_policy = STANDARD`
- Managed node group (Amazon Linux 2023, `t3.medium` × 2)
- All core components as **managed add-ons**: VPC CNI (with NetworkPolicy), kube-proxy, CoreDNS, Pod Identity Agent, metrics-server, EBS CSI (gp3 default StorageClass)
- **EKS Pod Identity** for add-on permissions (VPC CNI, EBS CSI, CloudWatch) instead of node-role permissions
- Optional CloudWatch Observability add-on (`monitoring_enabled`)
- Remote state in S3 with native locking (`use_lockfile`, no DynamoDB table)

Sibling repos: [azure-aks-terraform](https://github.com/lai3d/azure-aks-terraform) (AKS) · [gcp-gke-terraform](https://github.com/lai3d/gcp-gke-terraform) (GKE) · [alicloud-ack-terraform](https://github.com/lai3d/alicloud-ack-terraform) (ACK) · [tencentcloud-tke-terraform](https://github.com/lai3d/tencentcloud-tke-terraform) (TKE) · [digitalocean-doks-terraform](https://github.com/lai3d/digitalocean-doks-terraform) (DOKS) · [oci-oke-terraform](https://github.com/lai3d/oci-oke-terraform) (OKE) · [kubeadm-on-aws](https://github.com/lai3d/kubeadm-on-aws) (self-managed, no EKS).

## Layout

```
bootstrap/   # one-time: S3 bucket for Terraform state (local state)
terraform/   # VPC, IAM, EKS cluster, node group, add-ons (state in S3)
```

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.10
- [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html), configured (`aws sts get-caller-identity` works)
- kubectl
- Permissions to create VPC, IAM roles, EKS and S3 resources (e.g. `AdministratorAccess` in a lab account)

## 1. Bootstrap (once per account)

```bash
cd bootstrap
terraform init
terraform apply
terraform output -raw backend_hcl > ../terraform/backend.hcl
```

The bucket is versioned, encrypted, private, TLS-only and has `prevent_destroy = true`. The bootstrap state (`bootstrap/terraform.tfstate`) is local and git-ignored — keep it.

## 2. Cluster

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # adjust as needed
terraform init -backend-config=backend.hcl
terraform plan -out tfplan
terraform apply tfplan

$(terraform output -raw get_credentials_command)
kubectl get nodes
```

Takes ~15 minutes (the control plane alone is ~10).

## Main variables

| Variable | Default | Description |
|---|---|---|
| `region` | `ap-southeast-1` | AWS region |
| `cluster_name` | `demo-eks` | Cluster name and resource name prefix |
| `kubernetes_version` | `null` | `null` = current EKS default |
| `instance_types` | `["t3.medium"]` | Node instance types |
| `capacity_type` | `ON_DEMAND` | `ON_DEMAND` or `SPOT` |
| `node_min_size` / `node_desired_size` / `node_max_size` | `1` / `2` / `3` | Node group size |
| `api_public_cidrs` | `["0.0.0.0/0"]` | Who can reach the public API endpoint |
| `admin_principal_arns` | `[]` | Extra cluster admins (access entries) |
| `monitoring_enabled` | `false` | CloudWatch Observability add-on (Container Insights + logs) |
| `control_plane_log_types` | `[]` | Control plane logs to CloudWatch |

## Things that differ from AKS / GKE

- **Node groups don't autoscale on their own.** `min`/`max` are bounds only; something has to change the desired size — Cluster Autoscaler or Karpenter (not installed here), or EKS Auto Mode.
- **Pods get VPC IPs** (VPC CNI). Pod density per node is limited by ENIs/IPs: `t3.medium` fits **17 pods**. Prefix delegation or larger instances raise that.
- **Who can use `kubectl`** is controlled by EKS access entries, not Kubernetes RBAC alone. The identity that ran `apply` is admin; add others with `admin_principal_arns`.
- **Extended support costs 6×.** `upgrade_policy = STANDARD` makes EKS auto-upgrade when standard support ends instead.

## Cost

Roughly **USD 6–7/day** with defaults in ap-southeast-1: EKS control plane ($0.10/h), 2 × `t3.medium`, one NAT gateway (hourly + per-GB), EBS volumes. CloudWatch (if enabled) bills per metric and per GB of logs.

## Teardown

Delete in-cluster objects that created AWS resources first — `Service type=LoadBalancer`, Ingress/Gateway (load balancers) and PVCs (EBS volumes). Terraform doesn't know about them, and a leftover load balancer blocks VPC deletion.

```bash
kubectl get svc -A | grep LoadBalancer      # delete these
kubectl get pvc -A                          # and these, if the data can go
terraform destroy
```

The state bucket survives (`prevent_destroy`). To remove it: delete its object versions, set `prevent_destroy = false`, then `terraform destroy` in `bootstrap/`.
