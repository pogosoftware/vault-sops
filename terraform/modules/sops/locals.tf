locals {
  environments = toset(var.environments)

  # Immutable sub claim of the GitHub OIDC token: repo:<owner>@<owner_id>/<name>@<repo_id>
  github_subject_prefix = format(
    "repo:%s@%d/%s@%d",
    split("/", var.github_repository)[0], var.github_repository_owner_id,
    split("/", var.github_repository)[1], var.github_repository_id,
  )
}
