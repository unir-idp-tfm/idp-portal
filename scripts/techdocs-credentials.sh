#!/usr/bin/env bash
# Loads the AWS lab session credentials into every repository that publishes TechDocs, so
# their CI can write to the TechDocs bucket (ADR-17, idp-infra card A7).
#
# Why per repository: the organization is on GitHub Free, where organization secrets and
# variables do not reach private repositories. Why every session: AWS Academy credentials
# expire when the lab session ends, and the lab cannot create IAM users or OIDC providers.
#
# Usage: scripts/techdocs-credentials.sh [--dry-run] [repo ...]
#   Without repo names, it finds every repository of the organization with a mkdocs.yml at
#   the root. Run it at the start of each lab session, with the AWS CLI pointing at the
#   account that owns the bucket (the one that runs the cluster).
#
# Environment:
#   GITHUB_ORG          organization (default: unir-idp-tfm)
#   TECHDOCS_S3_BUCKET  bucket (default: tfm-idp-techdocs-<account of the credentials>)
#   AWS_PROFILE         AWS CLI profile with the lab session (default profile otherwise)
#
# Requires: aws (v2), gh (logged in, admin on the repositories) and jq.
# Secret values are passed to gh through stdin: they never appear in arguments or output.
set -euo pipefail

org="${GITHUB_ORG:-unir-idp-tfm}"
dry_run=false
repos=()

for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    -h | --help)
      sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    -*)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
    *) repos+=("$arg") ;;
  esac
done

for tool in aws gh jq; do
  command -v "$tool" >/dev/null || { echo "✖ $tool is required" >&2; exit 1; }
done

# 1. Credentials of the current lab session, and the account they belong to.
if ! account="$(aws sts get-caller-identity --query Account --output text 2>/dev/null)"; then
  echo "✖ The AWS credentials are missing or expired. Copy the ones of the current lab" >&2
  echo "  session (AWS Details → AWS CLI) into ~/.aws/credentials and run again." >&2
  exit 1
fi
creds="$(aws configure export-credentials --format process)"
key_id="$(printf '%s' "$creds" | jq -r '.AccessKeyId')"
secret_key="$(printf '%s' "$creds" | jq -r '.SecretAccessKey')"
session_token="$(printf '%s' "$creds" | jq -r '.SessionToken // empty')"
unset creds
if [ -z "$session_token" ]; then
  echo "✖ No session token: these are not AWS Academy lab credentials." >&2
  exit 1
fi

# 2. The bucket must be in this account: credentials of another member's lab could not
#    write to it, and the CI would fail with AccessDenied.
bucket="${TECHDOCS_S3_BUCKET:-tfm-idp-techdocs-$account}"
if ! aws s3api head-bucket --bucket "$bucket" >/dev/null 2>&1; then
  echo "✖ Bucket $bucket not found or not accessible with account $account." >&2
  echo "  Use the credentials of the account that runs the cluster (idp-infra bootstrap)." >&2
  exit 1
fi
echo "AWS account $account, bucket $bucket"

# 3. Repositories that publish TechDocs: those with a mkdocs.yml at the root.
if [ "${#repos[@]}" -eq 0 ]; then
  while IFS= read -r name; do
    if gh api "repos/$org/$name/contents/mkdocs.yml" --silent >/dev/null 2>&1; then
      repos+=("$name")
    fi
  done < <(gh repo list "$org" --no-archived --limit 200 --json name --jq '.[].name' | sort)
fi
if [ "${#repos[@]}" -eq 0 ]; then
  echo "✖ No repository of $org has a mkdocs.yml." >&2
  exit 1
fi

# 4. Same variable and secrets in each repository.
for name in "${repos[@]}"; do
  repo="$org/$name"
  if $dry_run; then
    echo "  would update $repo"
    continue
  fi
  gh variable set TECHDOCS_S3_BUCKET --repo "$repo" --body "$bucket" >/dev/null
  printf '%s' "$key_id" | gh secret set AWS_ACCESS_KEY_ID --repo "$repo" >/dev/null
  printf '%s' "$secret_key" | gh secret set AWS_SECRET_ACCESS_KEY --repo "$repo" >/dev/null
  printf '%s' "$session_token" | gh secret set AWS_SESSION_TOKEN --repo "$repo" >/dev/null
  echo "  ✓ $repo"
done

if ! $dry_run; then
  cat <<EOF

Done: ${#repos[@]} repositories. The credentials expire with this lab session.
Docs are published on the next push to main. To publish now without a push:
  idp-portal:  gh workflow run techdocs.yml --repo $org/idp-portal
  svc-<name>:  rerun the "Documentación (TechDocs)" job of its last CI run
               (gh run rerun <run-id> --repo $org/svc-<name> --job <job-id>)
EOF
fi
