# ---------------------------------------------------------------- Cluster role
data "aws_iam_policy_document" "cluster_assume" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "cluster" {
  name               = "${var.cluster_name}-cluster"
  assume_role_policy = data.aws_iam_policy_document.cluster_assume.json
}

resource "aws_iam_role_policy_attachment" "cluster" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

# ---------------------------------------------------------------- Node role
data "aws_iam_policy_document" "node_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "node" {
  name               = "${var.cluster_name}-node"
  assume_role_policy = data.aws_iam_policy_document.node_assume.json
}

# The VPC CNI's permissions are given to its own service account through
# Pod Identity (see eks.tf), not to the node role.
resource "aws_iam_role_policy_attachment" "node" {
  for_each = toset([
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly",
    "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore", # shell access via SSM, no SSH keys
  ])
  role       = aws_iam_role.node.name
  policy_arn = each.value
}

# ---------------------------------------------------------------- Pod Identity roles
data "aws_iam_policy_document" "pod_identity_assume" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

locals {
  # Add-on name => managed policy for its service account.
  pod_identity_roles = merge(
    {
      "vpc-cni"            = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
      "aws-ebs-csi-driver" = "arn:aws:iam::aws:policy/AmazonEBSCSIDriverPolicyV2"
    },
    var.monitoring_enabled ? {
      "amazon-cloudwatch-observability" = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
    } : {}
  )
}

resource "aws_iam_role" "addon" {
  for_each           = local.pod_identity_roles
  name               = "${var.cluster_name}-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_assume.json
}

resource "aws_iam_role_policy_attachment" "addon" {
  for_each   = local.pod_identity_roles
  role       = aws_iam_role.addon[each.key].name
  policy_arn = each.value
}
