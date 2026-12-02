# Common configuration of the secrets/<env> units - the environment is the unit's directory name.

locals {
  environment = basename(get_original_terragrunt_dir())
}

terraform {
  source = "${get_repo_root()}/terraform/modules//secrets"
}

# Backend (S3, key secrets/<env>/terraform.tfstate) comes from terraform/live/state.hcl,
# included by each secrets/<env>/terragrunt.hcl.

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    # address / namespace / token taken from VAULT_ADDR / VAULT_NAMESPACE / VAULT_TOKEN
    provider "vault" {}
  EOF
}

inputs = {
  environment  = local.environment
  secrets_file = "${get_repo_root()}/secrets/${local.environment}/secrets.yaml"
}
