# GCP infrastructure setup

Run the commands below from this directory in Google Cloud Shell as the organization admin

Stages 0-bootstrap and 1-cicd are initially applied manually but subsequent stages are handled by CI/CD

## 0-bootstrap

### Bootstrap and state migration

1. Run in Cloud Shell after cloning the repo:

```bash
gcloud config unset project &&
  tofu -chdir=0-bootstrap init -lockfile=readonly &&
  tofu -chdir=0-bootstrap apply &&
  STATE_BUCKET=$(tofu -chdir=0-bootstrap output -raw state_bucket) &&
  sed "s/REPLACE_WITH_STATE_BUCKET/$STATE_BUCKET/" 0-bootstrap/backend.tf.example > 0-bootstrap/backend.tf &&
  tofu -chdir=0-bootstrap init -lockfile=readonly -migrate-state
```

## 1-cicd

1. Install the [Google Cloud Build GitHub App](https://github.com/apps/google-cloud-build), go to app configuration, and copy the numeric ID from the installation URL (`https://github.com/settings/installations/<INSTALLATION_ID>`)
2. Create a classic GitHub PAT with `repo` and `read:user` scopes
3. Add the Secret Manager secret versions needed for Cloud Build Connection and apply `1-cicd`:

```bash
(
  read -rsp "GitHub PAT: " GITHUB_PAT && echo &&
    read -rp "GitHub installation ID: " GITHUB_INSTALLATION_ID &&
    SEED_PROJECT_ID=$(tofu -chdir=0-bootstrap output -raw seed_project_id) &&
    STATE_BUCKET=$(tofu -chdir=0-bootstrap output -raw state_bucket) &&
    TERRAFORM_SA_EMAIL=$(tofu -chdir=0-bootstrap output -raw terraform_sa_email) &&
    printf '%s' "$GITHUB_PAT" | gcloud secrets versions add cloudbuild-github-token \
      --project="$SEED_PROJECT_ID" --impersonate-service-account="$TERRAFORM_SA_EMAIL" --data-file=- &&
    printf '%s' "$GITHUB_INSTALLATION_ID" | gcloud secrets versions add cloudbuild-github-installation-id \
      --project="$SEED_PROJECT_ID" --impersonate-service-account="$TERRAFORM_SA_EMAIL" --data-file=- &&
    sed "s/REPLACE_WITH_STATE_BUCKET/$STATE_BUCKET/" 1-cicd/backend.tf.example > 1-cicd/backend.tf &&
    sed "s/REPLACE_WITH_STATE_BUCKET/$STATE_BUCKET/" 1-cicd/data.tf.example > 1-cicd/data.tf &&
    GOOGLE_IMPERSONATE_SERVICE_ACCOUNT="$TERRAFORM_SA_EMAIL" tofu -chdir=1-cicd init -lockfile=readonly &&
    GOOGLE_IMPERSONATE_SERVICE_ACCOUNT="$TERRAFORM_SA_EMAIL" tofu -chdir=1-cicd apply
)
```

## Downstream stages (`2-org`, `3-projects`)

1. Update state bucket reference in downstream stages:

```bash
STATE_BUCKET=$(tofu -chdir=0-bootstrap output -raw state_bucket) &&
  for FILE in 2-org/*.tf.example 3-projects/*.tf.example; do
    sed "s/REPLACE_WITH_STATE_BUCKET/$STATE_BUCKET/" "$FILE" > "${FILE%.example}"
  done
```
