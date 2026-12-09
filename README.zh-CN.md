# aws-eks-terraform

[English](README.md) | **简体中文**

[![terraform](https://github.com/lai3d/aws-eks-terraform/actions/workflows/terraform.yml/badge.svg)](https://github.com/lai3d/aws-eks-terraform/actions/workflows/terraform.yml)

用 Terraform 创建一个基础的 Amazon EKS 集群。全部使用原生 `aws_*` 资源编写（不用社区模块），每个部分都能直接看到：

- 跨 3 个可用区的 VPC：公有子网放负载均衡器，私有子网放节点，一个 NAT 网关
- EKS 使用 **access entries**（`authentication_mode = "API"`，不用 `aws-auth` ConfigMap），`upgrade_policy = STANDARD`
- 托管节点组（Amazon Linux 2023，`t3.medium` × 2）
- 核心组件全部是**托管 add-on**：VPC CNI（开启 NetworkPolicy）、kube-proxy、CoreDNS、Pod Identity Agent、metrics-server、EBS CSI（gp3 默认 StorageClass）
- add-on 的权限通过 **EKS Pod Identity** 授予（VPC CNI、EBS CSI、CloudWatch），而不是挂在节点角色上
- 可选的 CloudWatch Observability add-on（`monitoring_enabled`）
- 远程 state 存在 S3，使用原生锁（`use_lockfile`，不需要 DynamoDB 表）

姊妹仓库：[azure-aks-terraform](https://github.com/lai3d/azure-aks-terraform) (AKS) · [gcp-gke-terraform](https://github.com/lai3d/gcp-gke-terraform) (GKE) · [alicloud-ack-terraform](https://github.com/lai3d/alicloud-ack-terraform) (ACK) · [tencentcloud-tke-terraform](https://github.com/lai3d/tencentcloud-tke-terraform) (TKE) · [digitalocean-doks-terraform](https://github.com/lai3d/digitalocean-doks-terraform) (DOKS) · [oci-oke-terraform](https://github.com/lai3d/oci-oke-terraform) (OKE) · [kubeadm-on-aws](https://github.com/lai3d/kubeadm-on-aws) （自建，不用 EKS）。

## 目录结构

```
bootstrap/   # 一次性：创建存放 Terraform state 的 S3 bucket（本地 state）
terraform/   # VPC、IAM、EKS 集群、节点组、add-on（state 存在 S3）
```

## 前置条件

- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.10
- [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)，已配置好凭证（`aws sts get-caller-identity` 能正常返回）
- kubectl
- 有权限创建 VPC、IAM 角色、EKS 和 S3 资源（实验账户可以用 `AdministratorAccess`）

## 1. Bootstrap（每个账户一次）

```bash
cd bootstrap
terraform init
terraform apply
terraform output -raw backend_hcl > ../terraform/backend.hcl
```

这个 bucket 开启了版本控制和加密，禁止公开访问，只允许 TLS，并设置了 `prevent_destroy = true`。bootstrap 自己的 state（`bootstrap/terraform.tfstate`）保存在本地并被 gitignore，请保留好。

## 2. 集群

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # 按需修改
terraform init -backend-config=backend.hcl
terraform plan -out tfplan
terraform apply tfplan

$(terraform output -raw get_credentials_command)
kubectl get nodes
```

大约需要 15 分钟（控制面本身约 10 分钟）。

## 主要变量

| 变量 | 默认值 | 说明 |
|---|---|---|
| `region` | `ap-southeast-1` | AWS 区域 |
| `cluster_name` | `demo-eks` | 集群名，也是资源名前缀 |
| `kubernetes_version` | `null` | `null` 表示使用 EKS 当前默认版本 |
| `instance_types` | `["t3.medium"]` | 节点实例类型 |
| `capacity_type` | `ON_DEMAND` | `ON_DEMAND` 或 `SPOT` |
| `node_min_size` / `node_desired_size` / `node_max_size` | `1` / `2` / `3` | 节点组规模 |
| `api_public_cidrs` | `["0.0.0.0/0"]` | 允许访问公网 API 端点的网段 |
| `admin_principal_arns` | `[]` | 额外的集群管理员（access entries） |
| `monitoring_enabled` | `false` | CloudWatch Observability add-on（Container Insights + 日志） |
| `control_plane_log_types` | `[]` | 发送到 CloudWatch 的控制面日志类型 |

## 和 AKS / GKE 不同的地方

- **节点组不会自己自动扩缩。** `min`/`max` 只是上下限，需要有组件去改变期望节点数：Cluster Autoscaler 或 Karpenter（本项目未安装），或者使用 EKS Auto Mode。
- **Pod 使用 VPC IP**（VPC CNI）。每个节点能跑的 Pod 数受 ENI 和 IP 数量限制：`t3.medium` 最多 **17 个 Pod**。开启 prefix delegation 或换更大的实例可以提高上限。
- **谁能用 `kubectl`** 由 EKS access entries 控制，不只是 Kubernetes RBAC。执行 `apply` 的身份自动是管理员，其他人通过 `admin_principal_arns` 添加。
- **延长支持（extended support）贵 6 倍。** `upgrade_policy = STANDARD` 让 EKS 在标准支持结束时自动升级，而不是转入延长支持。

## 费用

默认配置在 ap-southeast-1 大约 **每天 6–7 美元**：EKS 控制面（$0.10/小时）、2 台 `t3.medium`、一个 NAT 网关（按小时 + 按流量）、EBS 卷。开启 CloudWatch 后还会按指标数和日志量计费。

## 销毁

先删掉集群里会创建 AWS 资源的对象：`Service type=LoadBalancer`、Ingress/Gateway（负载均衡器）和 PVC（EBS 卷）。Terraform 不知道这些资源，残留的负载均衡器会导致 VPC 删除失败。

```bash
kubectl get svc -A | grep LoadBalancer      # 删除这些
kubectl get pvc -A                          # 数据不需要的话也删掉
terraform destroy
```

State bucket 会保留下来（`prevent_destroy`）。要删除它：先删掉里面所有对象版本，把 `prevent_destroy` 改为 `false`，再在 `bootstrap/` 里执行 `terraform destroy`。
