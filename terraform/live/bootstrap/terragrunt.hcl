include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "state" {
  path   = find_in_parent_folders("state.hcl")
  expose = true
}

terraform {
  source = "../../modules//bootstrap"
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "aws" {
      region = "${include.state.locals.aws_region}"

      default_tags {
        tags = {
          Project   = "vault-sops"
          ManagedBy = "terraform"
        }
      }
    }

    # HCP_CLIENT_ID / HCP_CLIENT_SECRET from env
    provider "hcp" {}
  EOF
}

inputs = {
  state_bucket_prefix = include.state.locals.state_bucket_prefix

  # GitHub Actions -> AWS (OIDC), state of the secrets/<env> units
  # IDs = immutable sub claim (public identifiers, not secrets) - must match terraform/live/sops
  github_repository          = "pogosoftware/vault-sops"
  github_repository_owner_id = 99807267
  github_repository_id       = 1477539313
  github_environments        = ["dev", "stg", "prd"]

  # false = no HCP resources (no cost) - an existing Vault at local_vault_address.
  # Switching true -> false destroys the cluster - the age keys have to be written
  # to the new Vault again (README, "Moving to another Vault").
  hcp_vault_enabled    = true
  hcp_region           = include.state.locals.aws_region
  hcp_vault_tier       = "dev"
  hcp_vault_cluster_id = "vault-sops"
  hcp_hvn_id           = "vault-sops"
}
