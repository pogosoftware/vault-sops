# Root of the Terragrunt units - anchor for find_in_parent_folders("root.hcl").
#
# Terragrunt does not allow overriding an included generate block, so backend /
# provider are generated per stack:
#   state.hcl            - backend of all units (local -> S3)
#   bootstrap, sops      - providers (bootstrap: aws + hcp, sops: vault)
#   secrets/secrets.hcl  - module source + vault provider of the secrets units
