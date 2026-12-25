# GCP infrastructure setup

## 0-bootstrap

Creates the `bootstrap` folder, seed project, remote state bucket, `org-terraform` service account with admin impersonation, org-level IAM lockdown, and empty Secret Manager containers for GitHub Cloud Build credentials.

## 1-cicd

Connects the GitHub repository via Cloud Build 2nd-gen, provisions the `tfplans` bucket, and creates PR plan, `main` plan, and approval-gated apply triggers for stages `0-bootstrap` through `3-projects`.

## Downstream stages

- `2-org`: Creates the project and folder structure and enforces organization-wide policies.
- `3-projects`: Provisions app GCP projects and sets up CI/CD
- `4-app-infra`: Deploys app resources 

## Setup steps

Run the scripts below from this directory in Google Cloud Shell as the organization admin. OpenTofu should be installed into Cloud Shell beforehand

Stages `0-bootstrap` and `1-cicd` are initially applied manually; subsequent stages are handled by CI/CD

1. Run the bash script that will update backend configuration if not already set and deploy the 0-bootstrap stage infra:

```bash
./0-setup.sh
```

2. Install the [Google Cloud Build GitHub App](https://github.com/apps/google-cloud-build), go to app configuration, and copy the numeric ID from the installation URL (`https://github.com/settings/installations/<INSTALLATION_ID>`)
3. Create a classic GitHub PAT with `repo` and `read:user` scopes
4. Run the bash script which will ask for these secret values if not already set and deploy infra of this stage:

```bash
./1-setup.sh
```

5. Run the bash script that will update backend configuration if not already set:

```bash
./2-3-4-setup.sh
```
