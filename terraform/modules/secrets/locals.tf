locals {
  has_secrets = fileexists(var.secrets_file)

  # write-only values are not stored, so Terraform cannot diff them.
  # The update is driven by this version: a hash of the ENCRYPTED file
  # (sops rewrites iv / mac / lastmodified on every edit). No plaintext involved.
  secrets_version = local.has_secrets ? parseint(substr(filesha256(var.secrets_file), 0, 8), 16) : 0

  # Ephemeral value - usable only in write-only attributes
  secrets_json = (
    local.has_secrets && var.decrypt
    ? jsonencode(yamldecode(one(ephemeral.sops_file.secrets[*].raw)).stringData)
    : jsonencode({})
  )
}
