variable "state_bucket_prefix" {
  description = "Prefix of the S3 state bucket name. The AWS account id is appended (<prefix>-<account_id>) to make it globally unique."
  type        = string
  default     = "vault-sops-tfstate"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,36}$", var.state_bucket_prefix))
    error_message = "state_bucket_prefix: lowercase letters, digits and '-', max 37 chars (the account id suffix adds 13)."
  }
}

variable "state_noncurrent_version_days" {
  description = "Days after which noncurrent (overwritten) state versions are deleted."
  type        = number
  default     = 90
}

# -----------------------------------------------------------------------------
# HCP Vault
# -----------------------------------------------------------------------------
variable "hcp_vault_enabled" {
  description = <<-EOT
    Create the HCP Vault cluster. false = no HCP resources (no cost); the sops
    unit then targets an existing Vault at local_vault_address with VAULT_TOKEN from env.
    Switching true -> false DESTROYS the cluster with all its data - re-apply the
    sops and secrets/<env> units on the new Vault afterwards (README,
    "Moving to another Vault").
  EOT
  type        = bool
  default     = false
}

variable "hcp_hvn_id" {
  description = "ID of the HashiCorp Virtual Network."
  type        = string
  default     = "vault-sops"
}

variable "hcp_region" {
  description = "AWS region of the HVN / Vault cluster."
  type        = string
  default     = "eu-central-1"
}

variable "hcp_hvn_cidr" {
  description = "CIDR of the HVN (RFC1918, /16 - /25). Must not overlap with networks you peer with."
  type        = string
  default     = "172.25.16.0/20"
}

variable "hcp_vault_cluster_id" {
  description = "ID of the HCP Vault cluster."
  type        = string
  default     = "vault-sops"
}

variable "hcp_vault_tier" {
  description = "HCP Vault tier: dev, standard_small, standard_medium, standard_large, plus_small, plus_medium, plus_large."
  type        = string
  default     = "dev"
}

variable "hcp_vault_ip_allowlist" {
  description = "CIDRs allowed to reach the public endpoint (max 50). Empty = open to the internet (token auth still required)."
  type = list(object({
    address     = string
    description = optional(string)
  }))
  default = []
}

variable "local_vault_address" {
  description = "Address of an existing Vault, returned when hcp_vault_enabled = false."
  type        = string
  default     = "http://127.0.0.1:8200"
}

# -----------------------------------------------------------------------------
# GitHub Actions (OIDC) -> state of the secrets/<env> units
# -----------------------------------------------------------------------------
variable "github_repository" {
  description = "GitHub repository (<owner>/<name>) whose workflows may assume the role - checked in the sub claim."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "github_repository: <owner>/<name>."
  }
}

variable "github_repository_owner_id" {
  description = "Numeric ID of the owner (user / organization) of github_repository - part of the immutable sub claim (GET /orgs/<owner> -> id)."
  type        = number
}

variable "github_repository_id" {
  description = "Numeric ID of github_repository - part of the immutable sub claim (GET /repos/<owner>/<name> -> id)."
  type        = number
}

variable "github_environments" {
  description = "GitHub environments (= secrets/<env> units) whose apply jobs may assume the role."
  type        = list(string)
  default     = ["dev", "stg", "prd"]
}

variable "github_actions_role_name" {
  description = "Name of the IAM role assumed by GitHub Actions (AWS_ROLE_ARN repository variable)."
  type        = string
  default     = "vault-sops-github-actions"
}

variable "github_oidc_provider_create" {
  description = "Create the token.actions.githubusercontent.com OIDC provider. false = use the one that already exists in the account."
  type        = bool
  default     = true
}
