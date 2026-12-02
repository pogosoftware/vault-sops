# Vault configuration for the secrets units (policies, GitHub JWT auth) - run locally.
#
# The Vault address / namespace / token come from the bootstrap unit:
#   - HCP Vault enabled:  public endpoint, namespace "admin", HCP admin token,
#   - HCP Vault disabled: existing Vault at local_vault_address, VAULT_TOKEN from env.
#
#   (cd ../bootstrap && terragrunt apply)   # also refreshes the HCP admin token
#   terragrunt apply

include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "state" {
  path = find_in_parent_folders("state.hcl")
}

dependency "bootstrap" {
  config_path = "../bootstrap"

  # Only for commands that do not talk to Vault
  mock_outputs = {
    vault_address   = "http://127.0.0.1:8200"
    vault_namespace = ""
    vault_token     = ""
  }
  mock_outputs_allowed_terraform_commands = ["init", "validate"]
}

terraform {
  source = "../../modules//sops"

  # The vault provider (generated below) reads VAULT_ADDR / VAULT_NAMESPACE / VAULT_TOKEN
  extra_arguments "vault" {
    commands = get_terraform_commands_that_need_vars()

    env_vars = {
      VAULT_ADDR      = dependency.bootstrap.outputs.vault_address
      VAULT_NAMESPACE = dependency.bootstrap.outputs.vault_namespace
      VAULT_TOKEN     = dependency.bootstrap.outputs.vault_token != "" ? dependency.bootstrap.outputs.vault_token : get_env("VAULT_TOKEN", "")
    }
  }
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    # address / namespace / token taken from VAULT_ADDR / VAULT_NAMESPACE / VAULT_TOKEN
    provider "vault" {}
  EOF
}

inputs = {
  environments = ["dev", "stg", "prd"]

  # IDs = immutable sub claim (public identifiers, not secrets) - must match terraform/live/bootstrap
  github_repository          = "pogosoftware/vault-sops"
  github_repository_owner_id = 99807267
  github_repository_id       = 1477539313
}
