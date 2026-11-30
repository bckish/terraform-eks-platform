terraform {
  required_providers { aws = { source = "hashicorp/aws" } }
}

variable "cluster_name" { type = string }
variable "environment" { type = string }
variable "subnet_ids" { type = set(string) }

locals {
  minimum  = var.environment == "prod" ? 3 : 2
  maximum  = var.environment == "prod" ? 6 : 3
  policies = toset(["AmazonEKSWorkerNodePolicy", "AmazonEC2ContainerRegistryPullOnly", "AmazonEKS_CNI_Policy"])
  tags     = { Project = "portfolio-eks", Environment = var.environment, ManagedBy = "terraform" }
}

resource "aws_iam_role" "node" {
  name = "${var.cluster_name}-nodes"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "ec2.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
  tags = local.tags
}

resource "aws_iam_role_policy_attachment" "node" {
  for_each   = local.policies
  role       = aws_iam_role.node.name
  policy_arn = "arn:aws:iam::aws:policy/${each.key}"
}

resource "aws_launch_template" "node" {
  name_prefix = "${var.cluster_name}-nodes-"
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }
  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      encrypted             = true
      volume_type           = "gp3"
      volume_size           = 30
      delete_on_termination = true
    }
  }
  tags = local.tags
}

resource "aws_eks_node_group" "node" {
  cluster_name    = var.cluster_name
  node_group_name = "${var.environment}-workers"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = var.subnet_ids
  ami_type        = "AL2023_x86_64_STANDARD"
  capacity_type   = "ON_DEMAND"
  instance_types  = ["t3.medium"]
  scaling_config {
    min_size     = local.minimum
    desired_size = local.minimum
    max_size     = local.maximum
  }
  update_config { max_unavailable = 1 }
  launch_template {
    id      = aws_launch_template.node.id
    version = aws_launch_template.node.latest_version
  }
  tags       = local.tags
  depends_on = [aws_iam_role_policy_attachment.node]
}

output "controls" {
  value = {
    name        = aws_eks_node_group.node.node_group_name
    subnets     = aws_eks_node_group.node.subnet_ids
    minimum     = aws_eks_node_group.node.scaling_config[0].min_size
    desired     = aws_eks_node_group.node.scaling_config[0].desired_size
    maximum     = aws_eks_node_group.node.scaling_config[0].max_size
    unavailable = aws_eks_node_group.node.update_config[0].max_unavailable
    imdsv2      = aws_launch_template.node.metadata_options[0].http_tokens == "required"
    encrypted   = one(aws_launch_template.node.block_device_mappings).ebs[0].encrypted
    policies    = local.policies
  }
}
