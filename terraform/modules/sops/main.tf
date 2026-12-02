# -----------------------------------------------------------------------------
# Transit engine removed (SOPS uses age keys, see terraform/modules/secrets).
#
# The keys were created with deletion_allowed = false, so Terraform cannot
# delete them one by one. They are only forgotten here and are wiped together
# with the "sops" transit mount, which Terraform destroys because it is no
# longer in the configuration (the sops-<env> policies go the same way).
# Delete this block after the first apply without transit.
# -----------------------------------------------------------------------------
removed {
  from = vault_transit_secret_backend_key.env

  lifecycle {
    destroy = false
  }
}

# -----------------------------------------------------------------------------
# GitHub Actions -> Vault (OIDC / JWT auth) for terraform/live/secrets
#
# No static credentials: GitHub issues a signed OIDC token per job, Vault checks
# the signature (JWKS from oidc_discovery_url) and the "sub" claim:
#   repo:<repo>:pull_request         -> secrets-plan   (any PR job, no approval)
#   repo:<repo>:environment:<env>    -> secrets-<env>  (only after environment approval)
# -----------------------------------------------------------------------------
resource "vault_jwt_auth_backend" "github" {
  path               = var.github_jwt_path
  description        = "GitHub Actions OIDC"
  oidc_discovery_url = "https://token.actions.githubusercontent.com"
  bound_issuer       = "https://token.actions.githubusercontent.com"
}

# Plan: no secret data at all - only mount metadata (plan runs with decrypt=false
# and disable_read on the KV secret).
resource "vault_policy" "secrets_plan" {
  name = "secrets-plan"

  policy = templatefile("${path.module}/templates/secrets-plan.hcl.tftpl", {
    environments = var.environments
  })
}

# Apply: manage the <env> KV mount and its secrets, including <env>/sops with
# the age private key the job uses to decrypt the SOPS file.
resource "vault_policy" "secrets_apply" {
  for_each = local.environments

  name = "secrets-${each.key}"

  policy = templatefile("${path.module}/templates/secrets-apply.hcl.tftpl", {
    env = each.key
  })
}

resource "vault_jwt_auth_backend_role" "secrets_plan" {
  backend         = vault_jwt_auth_backend.github.path
  role_name       = "secrets-plan"
  role_type       = "jwt"
  user_claim      = "sub"
  bound_audiences = [var.github_oidc_audience]
  bound_claims    = { sub = "${local.github_subject_prefix}:pull_request" }
  token_policies  = [vault_policy.secrets_plan.name]
  token_ttl       = var.github_token_ttl
  token_max_ttl   = var.github_token_ttl
}

resource "vault_jwt_auth_backend_role" "secrets_apply" {
  for_each = local.environments

  backend         = vault_jwt_auth_backend.github.path
  role_name       = "secrets-${each.key}"
  role_type       = "jwt"
  user_claim      = "sub"
  bound_audiences = [var.github_oidc_audience]
  bound_claims    = { sub = "${local.github_subject_prefix}:environment:${each.key}" }
  token_policies  = [vault_policy.secrets_apply[each.key].name]
  token_ttl       = var.github_token_ttl
  token_max_ttl   = var.github_token_ttl
}
