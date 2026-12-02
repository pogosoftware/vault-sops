# -----------------------------------------------------------------------------
# GitHub Actions -> AWS (OIDC) - access to the state of the secrets/<env> units
#
# The workflow (aws-actions/configure-aws-credentials) exchanges the GitHub OIDC
# token for this role. Same "sub" claims as the Vault JWT roles, in GitHub's
# immutable format (owner and repository IDs - a renamed / re-created
# repository with the same name does not match):
#   repo:<owner>@<owner_id>/<name>@<repo_id>:pull_request       -> plan job
#   repo:<owner>@<owner_id>/<name>@<repo_id>:environment:<env>  -> apply job (after environment approval)
# The role reaches only the secrets/ prefix of the state bucket - never the
# bootstrap / sops state.
# -----------------------------------------------------------------------------
locals {
  github_oidc_url       = "https://token.actions.githubusercontent.com"
  github_secrets_prefix = "secrets/"
  github_oidc_provider  = var.github_oidc_provider_create ? aws_iam_openid_connect_provider.github[0].arn : data.aws_iam_openid_connect_provider.github[0].arn
  github_subject_prefix = format(
    "repo:%s@%d/%s@%d",
    split("/", var.github_repository)[0], var.github_repository_owner_id,
    split("/", var.github_repository)[1], var.github_repository_id,
  )
  github_actions_subject = concat(
    ["${local.github_subject_prefix}:pull_request"],
    [for env in var.github_environments : "${local.github_subject_prefix}:environment:${env}"],
  )
}

# One OIDC provider per URL per AWS account - reuse an existing one with
# github_oidc_provider_create = false.
resource "aws_iam_openid_connect_provider" "github" {
  count = var.github_oidc_provider_create ? 1 : 0

  url            = local.github_oidc_url
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_openid_connect_provider" "github" {
  count = var.github_oidc_provider_create ? 0 : 1

  url = local.github_oidc_url
}

data "aws_iam_policy_document" "github_actions_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.github_oidc_provider]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = local.github_actions_subject
    }
  }
}

resource "aws_iam_role" "github_actions" {
  name                 = var.github_actions_role_name
  description          = "GitHub Actions (${var.github_repository}) - state of the secrets/<env> units"
  assume_role_policy   = data.aws_iam_policy_document.github_actions_trust.json
  max_session_duration = 3600
}

# State + lock file (use_lockfile) of the secrets/<env> units only
data "aws_iam_policy_document" "github_actions_state" {
  statement {
    sid       = "ListSecretsState"
    actions   = ["s3:ListBucket"]
    resources = [module.state_bucket.s3_bucket_arn]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["${local.github_secrets_prefix}*"]
    }
  }

  statement {
    sid = "ReadWriteSecretsState"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
    ]
    resources = ["${module.state_bucket.s3_bucket_arn}/${local.github_secrets_prefix}*"]
  }
}

resource "aws_iam_role_policy" "github_actions_state" {
  name   = "secrets-state"
  role   = aws_iam_role.github_actions.id
  policy = data.aws_iam_policy_document.github_actions_state.json
}
