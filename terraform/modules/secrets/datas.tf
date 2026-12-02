# -----------------------------------------------------------------------------
# Decrypt the SOPS file - ephemeral, never stored in plan or state
# -----------------------------------------------------------------------------
ephemeral "sops_file" "secrets" {
  count = local.has_secrets && var.decrypt ? 1 : 0

  source_file = var.secrets_file
  input_type  = "yaml"
}
