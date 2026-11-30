mock_provider "aws" {}

variables {
  environment = "qa"
  subnet_ids  = ["subnet-00000000000000001", "subnet-00000000000000002"]
}

run "qa_private_control_plane" {
  command = plan
  assert {
    condition     = output.cluster_name == "portfolio-qa"
    error_message = "QA must use an isolated name."
  }
  assert {
    condition     = output.private_endpoint && !output.public_endpoint
    error_message = "Control plane must use private access."
  }
}

run "reject_invalid_environment" {
  command = plan
  variables { environment = "invalid" }
  expect_failures = [var.environment]
}

run "reject_single_subnet" {
  command = plan
  variables { subnet_ids = ["subnet-00000000000000001"] }
  expect_failures = [var.subnet_ids]
}

run "nodes_disabled_by_default" {
  command = plan
  assert {
    condition     = output.managed_node_controls == null
    error_message = "Worker creation must require explicit opt-in."
  }
}

run "qa_managed_nodes" {
  command = plan
  variables { enable_managed_nodes = true }
  assert {
    condition     = output.managed_node_controls.name == "qa-workers" && output.managed_node_controls.minimum == 2 && output.managed_node_controls.desired == 2 && output.managed_node_controls.maximum == 3
    error_message = "QA capacity must be bounded and independently named."
  }
  assert {
    condition     = output.managed_node_controls.subnets == var.subnet_ids && output.managed_node_controls.imdsv2 && output.managed_node_controls.encrypted && output.managed_node_controls.unavailable == 1
    error_message = "Private inputs, encrypted root, IMDSv2 and rolling update are required."
  }
  assert {
    condition     = output.managed_node_controls.policies == toset(["AmazonEKSWorkerNodePolicy", "AmazonEC2ContainerRegistryPullOnly", "AmazonEKS_CNI_Policy"])
    error_message = "Workers must use only worker, read-only registry and IPv4 CNI bootstrap policies."
  }
}

run "prod_managed_nodes" {
  command = plan
  variables {
    environment          = "prod"
    enable_managed_nodes = true
  }
  assert {
    condition     = output.managed_node_controls.name == "prod-workers" && output.managed_node_controls.minimum == 3 && output.managed_node_controls.maximum == 6 && output.private_endpoint && !output.public_endpoint
    error_message = "Production worker pool must use its own bounded capacity and private control plane."
  }
}
