output "state_bucket" {
  description = "Name of the S3 state bucket."
  value       = module.state_bucket.s3_bucket_id
}

output "state_bucket_region" {
  description = "Region of the S3 state bucket."
  value       = data.aws_region.current.region
}

output "hcp_vault_enabled" {
  description = "Whether the HCP Vault cluster is managed by this unit."
  value       = var.hcp_vault_enabled
}

output "vault_address" {
  description = "Vault address for the sops unit: HCP public endpoint or local_vault_address."
  value       = var.hcp_vault_enabled ? hcp_vault_cluster.this[0].vault_public_endpoint_url : var.local_vault_address
}

output "vault_namespace" {
  description = "Vault namespace (HCP: \"admin\", local: empty)."
  value       = var.hcp_vault_enabled ? hcp_vault_cluster.this[0].namespace : ""
}

output "vault_token" {
  description = "HCP Vault admin token, empty when HCP Vault is disabled (VAULT_TOKEN from env is used then)."
  value       = var.hcp_vault_enabled ? hcp_vault_cluster_admin_token.this[0].token : ""
  sensitive   = true
}

output "github_actions_role_arn" {
  description = "IAM role for GitHub Actions - set as the AWS_ROLE_ARN repository variable."
  value       = aws_iam_role.github_actions.arn
}
