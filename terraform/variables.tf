variable "region" {
  description = "AWS region."
  type        = string
  default     = "ap-southeast-1"
}

variable "cluster_name" {
  description = "EKS cluster name; also used as a prefix for related resources."
  type        = string
  default     = "demo-eks"
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version. null = the current EKS default."
  type        = string
  default     = null
}

# ---------------------------------------------------------------- Network
variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "az_count" {
  description = "Number of availability zones (EKS needs at least 2)."
  type        = number
  default     = 3
}

variable "api_public_cidrs" {
  description = "CIDRs allowed to reach the public Kubernetes API endpoint. Restrict to your IP for anything beyond a lab."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

# ---------------------------------------------------------------- Nodes
variable "instance_types" {
  type    = list(string)
  default = ["t3.medium"]
}

variable "capacity_type" {
  description = "ON_DEMAND or SPOT."
  type        = string
  default     = "ON_DEMAND"
}

variable "node_min_size" {
  type    = number
  default = 1
}

variable "node_desired_size" {
  description = "Initial node count. Managed node groups do not autoscale by themselves; see README."
  type        = number
  default     = 2
}

variable "node_max_size" {
  type    = number
  default = 3
}

variable "node_disk_size" {
  description = "Root volume size (GiB)."
  type        = number
  default     = 50
}

# ---------------------------------------------------------------- Access & add-ons
variable "admin_principal_arns" {
  description = "Extra IAM user/role ARNs granted cluster-admin via EKS access entries. The identity that creates the cluster is always admin."
  type        = list(string)
  default     = []
}

variable "monitoring_enabled" {
  description = "Install the Amazon CloudWatch Observability add-on (Container Insights + container logs). CloudWatch bills per metric and per GB of logs."
  type        = bool
  default     = false
}

variable "control_plane_log_types" {
  description = "EKS control plane log types sent to CloudWatch Logs (api, audit, authenticator, controllerManager, scheduler). Empty = off."
  type        = list(string)
  default     = []
}

variable "tags" {
  type = map(string)
  default = {
    managed_by = "terraform"
  }
}
