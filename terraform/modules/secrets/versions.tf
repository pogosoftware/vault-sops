terraform {
  # Write-only attributes (data_json_wo) and ephemeral variables require
  # Terraform >= 1.11 / OpenTofu >= 1.11
  required_version = ">= 1.11.0"

  required_providers {
    vault = {
      source  = "hashicorp/vault"
      version = "~> 5.0"
    }

    # Ephemeral sops_file - decrypted data never lands in plan / state.
    # Decrypts with the age key from SOPS_AGE_KEY / SOPS_AGE_KEY_FILE /
    # the default sops keys file.
    sops = {
      source  = "carlpett/sops"
      version = "~> 1.4"
    }
  }
}
