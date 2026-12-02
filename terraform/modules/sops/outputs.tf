output "github_jwt_path" {
  description = "Mount path of the JWT auth backend for GitHub Actions."
  value       = vault_jwt_auth_backend.github.path
}

output "github_roles" {
  description = "JWT roles: plan + apply per environment."
  value = merge(
    { plan = vault_jwt_auth_backend_role.secrets_plan.role_name },
    { for env, r in vault_jwt_auth_backend_role.secrets_apply : env => r.role_name },
  )
}
