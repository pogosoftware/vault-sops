# State backend + common settings of all units: bootstrap, sops and secrets/<env>.
# State key = path of the unit below terraform/live, e.g. secrets/dev/terraform.tfstate.
#
# Step 1 - first run, local state:
#   (cd terraform/live/bootstrap && terragrunt apply)
#   (cd terraform/live/sops && terragrunt apply)
#
# Step 2 - move the state to the S3 bucket created by the bootstrap unit:
#   comment out the "local" backend block below, uncomment the "S3" one, then
#   in each unit (bootstrap, sops, secrets/<env>):
#     terragrunt init -migrate-state
#   and delete the local terraform.tfstate* files once the migration succeeded.
#
# The secrets/<env> units run in GitHub Actions too - the runner reaches the
# bucket through the IAM role created by the bootstrap unit (prefix secrets/ only).

locals {
  aws_region = "eu-central-1"

  # Bucket name = <prefix>-<suffix> (created by the bootstrap unit,
  # must match local.state_bucket in terraform/modules/bootstrap/locals.tf)
  state_bucket_prefix = "vault-sops-tfstate"
  state_bucket        = "${local.state_bucket_prefix}-d5hw9"
}

# --- local backend (step 1) --------------------------------------------------
# State next to the unit's terragrunt.hcl, contains the HCP admin token -
# never commit (*.tfstate is in .gitignore).
# generate "backend" {
#   path      = "backend.tf"
#   if_exists = "overwrite_terragrunt"
#   contents  = <<-EOF
#     terraform {
#       backend "local" {
#         path = "${get_terragrunt_dir()}/terraform.tfstate"
#       }
#     }
#   EOF
# }

# --- S3 backend (step 2) -----------------------------------------------------
generate "backend" {
  path      = "backend.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    terraform {
      backend "s3" {
        bucket       = "${local.state_bucket}"
        key          = "${path_relative_to_include()}/terraform.tfstate"
        region       = "${local.aws_region}"
        encrypt      = true
        use_lockfile = true
      }
    }
  EOF
}
