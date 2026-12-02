locals {
  # Must match the bucket name in the S3 backend (terraform/live/state.hcl)
  state_bucket = "${var.state_bucket_prefix}-d5hw9"
}
