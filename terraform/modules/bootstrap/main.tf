# -----------------------------------------------------------------------------
# S3 bucket for Terraform state
#
# Created with local state on the first run, then the bootstrap and sops units
# migrate their state into it (see README, "Bootstrap").
# -----------------------------------------------------------------------------
module "state_bucket" {
  source  = "terraform-aws-modules/s3-bucket/aws"
  version = "5.18"

  bucket = local.state_bucket

  # Never delete a bucket that still holds state
  force_destroy = false

  # Private bucket, ACLs disabled
  block_public_acls        = true
  block_public_policy      = true
  ignore_public_acls       = true
  restrict_public_buckets  = true
  control_object_ownership = true
  object_ownership         = "BucketOwnerEnforced"

  # Reject plain HTTP requests
  attach_deny_insecure_transport_policy = true

  # Every state write is a new version - allows rollback of a broken state
  versioning = {
    enabled = true
  }

  server_side_encryption_configuration = {
    rule = {
      apply_server_side_encryption_by_default = {
        sse_algorithm = "AES256"
      }
    }
  }

  lifecycle_rule = [
    {
      id      = "noncurrent-state-versions"
      enabled = true
      filter  = {}

      noncurrent_version_expiration = {
        noncurrent_days = var.state_noncurrent_version_days
      }

      abort_incomplete_multipart_upload_days = 7
    },
  ]
}

# -----------------------------------------------------------------------------
# HCP Vault (optional - hcp_vault_enabled)
# -----------------------------------------------------------------------------
resource "hcp_hvn" "this" {
  count = var.hcp_vault_enabled ? 1 : 0

  hvn_id         = var.hcp_hvn_id
  cloud_provider = "aws"
  region         = var.hcp_region
  cidr_block     = var.hcp_hvn_cidr
}

resource "hcp_vault_cluster" "this" {
  count = var.hcp_vault_enabled ? 1 : 0

  cluster_id = var.hcp_vault_cluster_id
  hvn_id     = hcp_hvn.this[0].hvn_id
  tier       = var.hcp_vault_tier

  # Reachable from the local machine and the self-hosted GitHub runner
  public_endpoint = true

  dynamic "ip_allowlist" {
    for_each = var.hcp_vault_ip_allowlist

    content {
      address     = ip_allowlist.value.address
      description = ip_allowlist.value.description
    }
  }
}

# Admin token (namespace "admin") used by the sops unit.
# The provider refreshes it when it is about to expire - re-run apply of this unit.
resource "hcp_vault_cluster_admin_token" "this" {
  count = var.hcp_vault_enabled ? 1 : 0

  cluster_id = hcp_vault_cluster.this[0].cluster_id
}
