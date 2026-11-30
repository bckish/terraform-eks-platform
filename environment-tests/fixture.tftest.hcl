mock_provider "aws" {}

run "environment_fixture" {
  command = plan
  assert {
    condition     = output.cluster_name == "portfolio-${var.environment}"
    error_message = "Each fixture must have its environment-specific cluster name."
  }
  assert {
    condition     = output.private_endpoint && !output.public_endpoint && length(var.subnet_ids) == 2
    error_message = "Require two private control-plane subnets and private-only access."
  }
}
