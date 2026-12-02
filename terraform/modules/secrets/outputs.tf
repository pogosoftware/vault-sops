output "mount_path" {
  description = "Path of the KV v2 mount."
  value       = vault_mount.kv.path
}

output "secret_path" {
  description = "Full path of the secret (vault kv get <secret_path>), null if the secrets file does not exist."
  value       = one([for s in vault_kv_secret_v2.config : "${s.mount}/${s.name}"])
}

output "secrets_version" {
  description = "data_json_wo_version - hash of the encrypted secrets file."
  value       = local.secrets_version
}

output "sops_secret_path" {
  description = "Path of the secret with the age private key (vault kv get -field=age_key <sops_secret_path>)."
  value       = "${vault_kv_secret_v2.sops.mount}/${vault_kv_secret_v2.sops.name}"
}
