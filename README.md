# vault-sops

Secrets kept in git as SOPS-encrypted files (one age key per environment) and synced to HashiCorp Vault
KV v2 by Terraform / Terragrunt, with a GitHub Actions plan → approval → apply flow.

## Overview

All units share one backend (`terraform/live/state.hcl`, state key = unit path, e.g.
`secrets/dev/terraform.tfstate`):

| Unit                           | Module                        | Creates                                                              |
|--------------------------------|-------------------------------|----------------------------------------------------------------------|
| `terraform/live/bootstrap`     | `terraform/modules/bootstrap` | S3 state bucket (`terraform-aws-modules/s3-bucket`), IAM role for GitHub Actions (OIDC), optionally HVN + **HCP Vault** + admin token |
| `terraform/live/sops`          | `terraform/modules/sops`      | Vault configuration: policies, JWT auth for GitHub Actions — see [below](#sops-vault-configuration) |
| `terraform/live/secrets/<env>` | `terraform/modules/secrets`   | KV v2 mount `<env>`, age key `<env>/sops`, secrets `<env>/config` — see [Secrets → Vault KV](#secrets--vault-kv) |

Environments: `dev`, `stg`, `prd`.

The `sops` unit takes the Vault address / namespace / token from the `bootstrap` outputs (`dependency`), so
it always configures the currently active Vault. Separate units are required because the `vault` provider
cannot be configured from a resource created in the same apply.

```sh
(cd terraform/live/bootstrap && terragrunt apply)
(cd terraform/live/sops && terragrunt apply)
```

## Bootstrap

### Vault: HCP vs. self-managed

`hcp_vault_enabled` in `terraform/live/bootstrap/terragrunt.hcl`:

| Value              | Vault                                             | `VAULT_ADDR`                | `VAULT_NAMESPACE` | Token                             |
|--------------------|---------------------------------------------------|-----------------------------|-------------------|-----------------------------------|
| `true`             | HCP Vault Dedicated (tier `dev`), public endpoint | `vault_public_endpoint_url` | `admin`           | `hcp_vault_cluster_admin_token`   |
| `false` (default)  | no HCP resources — an existing Vault at `local_vault_address` | `local_vault_address` | —        | `VAULT_TOKEN` from env            |

The GitHub Actions workflow runs on GitHub-hosted runners, so in practice it needs HCP Vault (a publicly
reachable endpoint) — see [GitHub-hosted runners](#github-hosted-runners).

### Credentials

```sh
export AWS_PROFILE=<profile>                     # S3 bucket / IAM (always)
export HCP_CLIENT_ID=... HCP_CLIENT_SECRET=...   # HCP service principal (only hcp_vault_enabled = true)
export VAULT_TOKEN=<token>                       # only hcp_vault_enabled = false
```

The HCP admin token lives ~6h — the provider refreshes it on the next apply of the `bootstrap` unit, so
always apply `bootstrap` before `sops`.

⚠️ Switching `true` → `false` (or back) **destroys the HCP cluster with all its data**, including the age keys
in `<env>/sops`. SOPS files do not depend on Vault, so on the new Vault it is enough to apply `sops`, then
`secrets/<env>` with `TF_VAR_age_key` and `-replace` of the secrets — see
[Moving to another Vault](#moving-to-another-vault).

### First run and state migration to S3

1. Local state (`local` backend in `terraform/live/state.hcl`):
   ```sh
   (cd terraform/live/bootstrap && terragrunt apply)
   (cd terraform/live/sops && terragrunt apply)
   ```
2. In `terraform/live/state.hcl` comment out the `generate "backend"` block with the `local` backend
   and uncomment the `s3` one (bucket `local.state_bucket`, key `<unit>/terraform.tfstate`,
   locking via `use_lockfile`).
3. Migrate every unit that has a local state:
   ```sh
   (cd terraform/live/bootstrap && terragrunt init -migrate-state)
   (cd terraform/live/sops && terragrunt init -migrate-state)
   (cd terraform/live/secrets/dev && terragrunt init -migrate-state)
   ```
4. Once the migration succeeded, delete the local `terraform/live/**/terraform.tfstate*` files
   (the `bootstrap` state contains the HCP admin token).

Bucket: versioning, SSE (AES256), public access block, `BucketOwnerEnforced`, a policy enforcing TLS,
`force_destroy = false`, noncurrent state versions expire after 90 days.

The state of the `secrets/<env>` units holds no secret values (write-only attributes, ephemeral `age_key`),
so the CI `plan` job may read it too — through the IAM role from `bootstrap` (prefix `secrets/` only).

### `sops`: Vault configuration

Module `terraform/modules/sops`:

- JWT auth `github-actions` (GitHub OIDC) with roles `secrets-plan` and `secrets-<env>` — see
  [Secrets → Vault KV](#secrets--vault-kv),
- policies `secrets-plan` (no access to data) and `secrets-<env>` (the `<env>` mount and all secrets in it,
  including the age key `<env>/sops`).

The transit engine (previously used for the SOPS keys) is being removed: the `removed` block in
`terraform/modules/sops/main.tf` forgets the keys (`deletion_allowed = false` does not allow deleting them
one by one), while the `sops` mount and the `sops-<env>` policies are destroyed on apply. After the first
apply without transit the `removed` block can be deleted.

## Moving to another Vault

SOPS files are encrypted with age keys, so they do not depend on the Vault instance. A new Vault only needs
the configuration (`sops`) and the age keys written again:

```sh
# 1. switch hcp_vault_enabled, apply bootstrap and sops against the new Vault
(cd terraform/live/bootstrap && terragrunt apply)
(cd terraform/live/sops && terragrunt apply)

# 2. for every environment: mount + age key + secrets
cd terraform/live/secrets/dev
export TF_VAR_age_key=$(grep '^AGE-SECRET-KEY-' ../../../../keys/dev.agekey)
export SOPS_AGE_KEY_FILE=<sops keys file>
terragrunt apply \
  -replace='vault_kv_secret_v2.sops' \
  -replace='vault_kv_secret_v2.config[0]'
```

`-replace` is required because both secrets have `disable_read = true` — Terraform cannot see that they are
missing in the new Vault (the mount is recreated on its own, its refresh works normally).

## SOPS

`.sops.yaml` maps directories to (public) age keys: `secrets/dev/` → key `dev`, `secrets/stg/` → `stg`,
`secrets/prd/` → `prd`. Only the `stringData` field is encrypted (Kubernetes Secret format; a `data` field
with base64 values is not supported).

**Encrypting** needs only `.sops.yaml` (public keys) — no Vault. **Decrypting** needs the environment's
private key: locally in the sops keys file, in CI from Vault (`<env>/sops`).

### age keys (generated by hand)

Every environment has its own key. Requires `age` (`brew install age`):

```sh
env=dev
age-keygen -o "keys/$env.agekey"              # private key (keys/ and *.agekey are in .gitignore)
age-keygen -y "keys/$env.agekey"              # public key age1... -> .sops.yaml
cat "keys/$env.agekey" >> <sops keys file>    # e.g. ~/.config/sops/age/keys.txt
```

sops keys file: `SOPS_AGE_KEY_FILE`, otherwise `$XDG_CONFIG_HOME/sops/age/keys.txt` and, on macOS without
`XDG_CONFIG_HOME`, `~/Library/Application Support/sops/age/keys.txt`. sops does not expand `~` — use
`$HOME` (`export SOPS_AGE_KEY_FILE="$HOME/.config/sops/age/keys.txt"`). The VS Code SOPS extension reads
the environment only when VS Code starts — restart it after changing the variable.

The private key goes to Vault through Terraform (`TF_VAR_age_key`, apply of the `secrets/<env>` unit).

### Files

One environment = one file `secrets/<env>/secrets.yaml`:

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: my-secret
  namespace: default
type: Opaque
stringData:
  username: admin
  password: password123
```

```sh
sops -e -i secrets/dev/secrets.yaml      # encrypts with the dev public key
sops edit secrets/dev/secrets.yaml       # edit (needs the private key)
sops -d secrets/dev/secrets.yaml
```

### Key rotation

1. New key (`age-keygen`) into the sops keys file — the old one stays; the new public key into `.sops.yaml`.
2. `sops updatekeys -y secrets/<env>/secrets.yaml` (decrypts with the old key, encrypts with the new one).
3. Locally: apply `secrets/<env>` with the new `TF_VAR_age_key` and a bumped `age_key_version`.
4. `.sops.yaml`, the file and the new version in one PR.

Between step 3 and the merge of the PR, Vault already has the new key while `main` still has the file
encrypted with the old one — an apply from CI fails in that window.

## Secrets → Vault KV

Module `terraform/modules/secrets`, units `terraform/live/secrets/{dev,stg,prd}` (environment = directory name).

- enables a **KV v2** engine at path `<env>`,
- writes the age private key as `<env>/sops` (key `age_key`) — the `age_key` variable is `ephemeral` and the
  write goes through `data_json_wo`, so **the key is in neither the plan nor the state**. Vault receives it only
  when `age_key_version` changes (creation, rotation):
  ```sh
  vault kv get -field=age_key dev/sops
  ```
- decrypts `secrets/<env>/secrets.yaml` (ephemeral `sops_file`, key from `SOPS_AGE_KEY` /
  `SOPS_AGE_KEY_FILE`) and writes **all `stringData` keys** as a single secret `<env>/config`:
  ```sh
  vault kv get dev/config
  ```
- values go through `data_json_wo` (write-only) — **they are in neither the plan nor the state**,
- no `secrets.yaml` file → only the mount and `<env>/sops` are created,
- `precondition`: an apply with `decrypt = true` and no `age_key` is blocked (never writes an empty key).

**New environment — the first apply is always local** with `TF_VAR_age_key`: CI reads the key from
`<env>/sops`, so before the first write it has nowhere to get it from.

### Change detection

Terraform cannot see write-only values, so updates are driven by `data_json_wo_version` = hash of the
**encrypted** file (SOPS changes `iv` / `mac` / `lastmodified` on every edit). Consequences:

- every edit of the file (even a single value, or `sops updatekeys`) = a new version of `<env>/config` in KV,
- `disable_read = true` — Terraform does not read the secret from Vault, so **a manual change in Vault is not
  detected** (it gets overwritten on the next change of the file). The same applies to `<env>/sops`.

### Workflow (PR)

`.github/workflows/vault.yaml` → for every environment the reusable `.github/workflows/terraform-secrets.yaml`:

| Job     | When                                         | Vault role      | Can                                              |
|---------|----------------------------------------------|-----------------|--------------------------------------------------|
| `plan`  | every PR                                     | `secrets-plan`  | only read the mount configuration; does **not** decrypt (`TF_VAR_decrypt=false`), has no age key |
| `apply` | the plan has changes **and** the environment is approved | `secrets-<env>` | reads the age key from `<env>/sops` (`SOPS_AGE_KEY`), decrypts, manages the `<env>` mount and secrets |

Both jobs also log in to AWS (`aws-actions/configure-aws-credentials`, role `AWS_ROLE_ARN`) — state on S3.

`apply` plans again on the same commit (with `decrypt=true`) and runs `apply -auto-approve`.
Never run apply with `decrypt=false` — the secret would be overwritten with an empty object.

### How the login works (GitHub OIDC → Vault JWT auth)

The repository holds **no Vault or AWS credentials** (nothing in GitHub Secrets). The jobs log in to AWS (state)
the same way: an OIDC token with `aud` = `sts.amazonaws.com` → `AssumeRoleWithWebIdentity` on the role from
`bootstrap`, whose trust policy checks the same `sub` claim.

1. The job has `permissions: id-token: write`, so it can request a **GitHub OIDC token** (a JWT signed by
   `https://token.actions.githubusercontent.com`, valid for a few minutes). Among others it contains:
   - `aud` = `vault` (set in the workflow, `jwtGithubAudience`),
   - `sub` = the job context in GitHub's immutable format (owner and repository IDs), e.g.
     `repo:pogosoftware@99807267/vault-sops@1477539313:pull_request` or
     `repo:pogosoftware@99807267/vault-sops@1477539313:environment:prd`
     (IDs: `github_repository_owner_id` / `github_repository_id` in `bootstrap` and `sops`).
2. `hashicorp/vault-action` sends this JWT to `auth/github-actions/login` with the role name.
3. Vault fetches GitHub's public keys (`oidc_discovery_url` → JWKS), verifies the signature, `iss`, `aud`
   and **`sub` must exactly match the role's `bound_claims.sub`**.
4. Vault issues a token (TTL 15 min) with the role's policies; the action exports it as `VAULT_TOKEN`.

Why this protects the secrets:

- GitHub puts `sub` = `...:environment:prd` into the token **only** in a job with `environment: prd`, and such
  a job starts only **after the environment is approved**. Without the approval there is no way to get the
  `secrets-prd` role — even if someone changes the workflow in a PR (the changed workflow still goes through
  the approval),
- the role available without approval (`secrets-plan`) gives no access to secret data or to the age keys
  (`<env>/sops`); the S3 state the plan reads contains neither secrets nor keys,
- there is no long-lived secret that could leak — every Vault token is short-lived and bound to a job.

Requirement: Vault must be able to reach `https://token.actions.githubusercontent.com` (JWKS download).

### Setup

1. Units `bootstrap` (IAM role) and `sops` (JWT auth, policies and roles) — locally:
   ```sh
   (cd terraform/live/bootstrap && terragrunt apply)
   (cd terraform/live/sops && terragrunt apply)
   ```
   If the AWS account already has the `token.actions.githubusercontent.com` OIDC provider, set
   `github_oidc_provider_create = false` in the `inputs` of the `bootstrap` unit.
2. First apply of every `secrets/<env>` locally with `TF_VAR_age_key` (see [Running locally](#running-locally)).
3. GitHub → Settings → Environments: create `dev`, `stg`, `prd` and enable **Required reviewers** on each.
4. Repository variables:
   - `AWS_ROLE_ARN` — `terragrunt output -raw github_actions_role_arn` in `terraform/live/bootstrap` (required),
   - `VAULT_ADDR` — `terragrunt output -raw vault_address` in `terraform/live/bootstrap` (required),
   - `VAULT_NAMESPACE` — `admin` (HCP Vault),
   - `AWS_REGION` (default `eu-central-1`).

   A missing `AWS_ROLE_ARN` or `VAULT_ADDR` stops the job at its first step with a clear error.

### Reviewing secret changes

The plan does not show values (decryption is disabled). When a PR changes `secrets/<env>/secrets.yaml`,
the reviewer checks the change locally before approving:

```sh
git fetch origin pull/<PR>/head:pr-<PR>
diff <(git show main:secrets/dev/secrets.yaml | sops -d --input-type yaml --output-type yaml /dev/stdin) \
     <(git show pr-<PR>:secrets/dev/secrets.yaml | sops -d --input-type yaml --output-type yaml /dev/stdin)
```

and reviews the diff of `.github/` and `terraform/` — the environment approval runs the code from the PR.

### Running locally

```sh
cd terraform/live/secrets/dev
export AWS_PROFILE=<profile>                                                # state on S3
# root / admin token, or a token with the same policy as in CI:
export VAULT_TOKEN=$(vault token create -policy=secrets-dev -ttl=15m -field=token)
export TF_VAR_age_key=$(grep '^AGE-SECRET-KEY-' ../../../../keys/dev.agekey)  # dev private key (one line)
export SOPS_AGE_KEY_FILE="$HOME/.config/sops/age/keys.txt"                  # decrypts secrets.yaml
terragrunt plan
TF_VAR_decrypt=false terragrunt plan   # like CI: no decryption, no key
```

## GitHub-hosted runners

The jobs run on `ubuntu-latest`. The tools are installed by the `.github/actions/setup-terragrunt` action:

- Terraform (`hashicorp/setup-terraform`, `terraform_wrapper: false`),
- Terragrunt — the binary from the GitHub release, verified with SHA-256.

The versions live in the `env` of the `terraform-secrets.yaml` workflow (`TERRAFORM_VERSION`,
`TERRAGRUNT_VERSION`, `TERRAGRUNT_SHA256`). When bumping Terragrunt, update the checksum too
(`SHA256SUMS` of the release, entry `terragrunt_linux_amd64`).

Vault requirements:

- **CI works only with a publicly reachable Vault** — in practice HCP Vault (`hcp_vault_enabled = true`)
  with its public endpoint,
- `hcp_vault_ip_allowlist` must be empty — the IP addresses of GitHub runners change
  (access still requires a token from JWT auth).
