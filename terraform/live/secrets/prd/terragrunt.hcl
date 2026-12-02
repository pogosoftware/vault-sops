# Secrets of the environment named after this directory:
#   secrets/<env>/secrets.yaml (SOPS) -> Vault KV v2 <env>/config
#
# Run by .github/workflows/terraform-secrets.yaml (plan with TF_VAR_decrypt=false,
# apply after environment approval). Locally:
#   export VAULT_TOKEN=...          # a token with the secrets-<env> policy
#   export TF_VAR_age_key=...       # age private key of this environment (AGE-SECRET-KEY-1...)
#   export SOPS_AGE_KEY_FILE=...    # keys file used to decrypt secrets/<env>/secrets.yaml
#   terragrunt plan

include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "state" {
  path = find_in_parent_folders("state.hcl")
}

include "secrets" {
  path = find_in_parent_folders("secrets.hcl")
}
