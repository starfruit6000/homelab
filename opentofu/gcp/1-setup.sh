#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/1-cicd"

SEED_PROJECT_ID=$(tofu -chdir=../0-bootstrap output -raw seed_project_id)
STATE_BUCKET=$(tofu -chdir=../0-bootstrap output -raw state_bucket)
TERRAFORM_SA_EMAIL=$(tofu -chdir=../0-bootstrap output -raw terraform_sa_email)

GCLOUD_OPTS=(
  --project="$SEED_PROJECT_ID"
  --impersonate-service-account="$TERRAFORM_SA_EMAIL"
)

if ! gcloud secrets versions describe latest --secret=cloudbuild-github-token "${GCLOUD_OPTS[@]}" >/dev/null 2>&1; then
  read -rsp "GitHub PAT: " GITHUB_PAT
  echo
  printf '%s' "$GITHUB_PAT" | gcloud secrets versions add cloudbuild-github-token "${GCLOUD_OPTS[@]}" --data-file=-
fi

if ! gcloud secrets versions describe latest --secret=cloudbuild-github-installation-id "${GCLOUD_OPTS[@]}" >/dev/null 2>&1; then
  read -rp "GitHub installation ID: " GITHUB_INSTALLATION_ID
  printf '%s' "$GITHUB_INSTALLATION_ID" | gcloud secrets versions add cloudbuild-github-installation-id "${GCLOUD_OPTS[@]}" --data-file=-
fi

for FILE in *.tf.example; do
  sed "s/REPLACE_WITH_STATE_BUCKET/$STATE_BUCKET/" "$FILE" >"${FILE%.example}"
done

GOOGLE_IMPERSONATE_SERVICE_ACCOUNT="$TERRAFORM_SA_EMAIL" tofu init -lockfile=readonly
GOOGLE_IMPERSONATE_SERVICE_ACCOUNT="$TERRAFORM_SA_EMAIL" tofu apply
