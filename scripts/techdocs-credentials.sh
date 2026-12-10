#!/usr/bin/env bash
# Loads the AWS lab session credentials as organization secrets, so the CI of every public
# repository can publish TechDocs to the bucket the portal reads (ADR-17, idp-infra card A7).
#
# Why organization level: on GitHub Free, organization secrets and variables reach public
# repositories only; the repositories that publish docs (idp-portal and the svc-* created by
# the templates) are public. Why every session: AWS Academy credentials expire when the lab
# session ends, and the lab cannot create IAM users or OIDC providers.
#
# Usage: scripts/techdocs-credentials.sh [--dry-run]
#   Run it at the start of each lab session, with the AWS CLI pointing at the account that
#   owns the bucket (the one that runs the cluster). It also removes repository copies of
#   these secrets and of TECHDOCS_S3_BUCKET: they take precedence over the organization ones.
#
# Environment:
#   GITHUB_ORG          organization (default: unir-idp-tfm)
#   TECHDOCS_S3_BUCKET  bucket (default: tfm-idp-techdocs-<account of the credentials>)
#   AWS_PROFILE         AWS CLI profile with the lab session (default profile otherwise)
#
# Requires: aws (v2), jq and gh logged in as an organization owner with the admin:org scope
# (gh auth refresh -h github.com -s admin:org).
# Secret values are passed to gh through stdin: they never appear in arguments or output.
set -euo pipefail

org="${GITHUB_ORG:-unir-idp-tfm}"
dry_run=false
secrets=(AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN)

for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    -h | --help)
      sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

for tool in aws gh jq; do
  command -v "$tool" >/dev/null || { echo "✖ $tool is required" >&2; exit 1; }
done

# 0. Organization secrets need an owner token with admin:org.
if ! gh api "orgs/$org/actions/secrets" --silent >/dev/null 2>&1; then
  echo "✖ gh cannot manage the secrets of $org. Log in as an organization owner and run:" >&2
  echo "  gh auth refresh -h github.com -s admin:org" >&2
  exit 1
fi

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

run() {
  if $dry_run; then echo "  would run: $*"; else "$@" >/dev/null; fi
}

# 3. Organization variable and secrets, visible to every repository (on Free, only the
#    public ones actually receive them).
run gh variable set TECHDOCS_S3_BUCKET --org "$org" --visibility all --body "$bucket"
if $dry_run; then
  echo "  would set organization secrets: ${secrets[*]}"
else
  printf '%s' "$key_id" | gh secret set AWS_ACCESS_KEY_ID --org "$org" --visibility all >/dev/null
  printf '%s' "$secret_key" | gh secret set AWS_SECRET_ACCESS_KEY --org "$org" --visibility all >/dev/null
  printf '%s' "$session_token" | gh secret set AWS_SESSION_TOKEN --org "$org" --visibility all >/dev/null
fi
$dry_run || echo "  ✓ organization $org: TECHDOCS_S3_BUCKET and ${secrets[*]}"

# 4. Repository copies hide the organization values (older sessions, or repositories set up
#    before this script moved to organization level): remove them. Also warn about private
#    repositories with docs, which do not receive organization secrets on Free.
while IFS=$'\t' read -r name visibility; do
  repo="$org/$name"
  for s in $(gh secret list --repo "$repo" --json name --jq '.[].name' 2>/dev/null); do
    case " ${secrets[*]} " in
      *" $s "*)
        run gh secret delete "$s" --repo "$repo"
        $dry_run || echo "  ✓ $repo: removed repository secret $s"
        ;;
    esac
  done
  if gh variable list --repo "$repo" --json name --jq '.[].name' 2>/dev/null | grep -qx TECHDOCS_S3_BUCKET; then
    run gh variable delete TECHDOCS_S3_BUCKET --repo "$repo"
    $dry_run || echo "  ✓ $repo: removed repository variable TECHDOCS_S3_BUCKET"
  fi
  if [ "$visibility" != "PUBLIC" ] &&
    gh api "repos/$repo/contents/mkdocs.yml" --silent >/dev/null 2>&1; then
    echo "  ⚠ $repo is $visibility and has a mkdocs.yml: it does not receive organization secrets."
  fi
done < <(gh repo list "$org" --no-archived --limit 200 --json name,visibility \
  --jq '.[] | [.name, .visibility] | @tsv' | sort)

if ! $dry_run; then
  cat <<EOF

Done. The credentials expire with this lab session.
Docs are published on the next push to main. To publish now without a push:
  idp-portal:  gh workflow run techdocs.yml --repo $org/idp-portal
  svc-<name>:  rerun the "Documentación (TechDocs)" job of its last CI run
               (gh run rerun <run-id> --repo $org/svc-<name> --job <job-id>)
EOF
fi
