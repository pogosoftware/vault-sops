variable "environments" {
  description = "Environments - each gets a secrets-<env> policy and JWT role."
  type        = list(string)

  validation {
    condition     = length(var.environments) > 0 && alltrue([for e in var.environments : can(regex("^[a-z0-9-]+$", e))])
    error_message = "environments: non-empty list of [a-z0-9-] names."
  }
}

variable "github_repository" {
  description = "GitHub repository (<owner>/<name>) allowed to log in via OIDC - checked in the sub claim."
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

variable "github_jwt_path" {
  description = "Mount path of the JWT auth backend for GitHub Actions."
  type        = string
  default     = "github-actions"
}

variable "github_oidc_audience" {
  description = "Expected aud claim of the GitHub OIDC token (jwtGithubAudience in the workflow)."
  type        = string
  default     = "vault"
}

variable "github_token_ttl" {
  description = "TTL of the Vault token issued to a GitHub Actions job (seconds)."
  type        = number
  default     = 900
}
