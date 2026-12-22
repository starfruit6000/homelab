# GCP infrastructure setup

Run the scripts below from this directory in Google Cloud Shell as the organization admin. OpenTofu should be installed into Cloud Shell beforehand

Stages `0-bootstrap` and `1-cicd` are initially applied manually; subsequent stages are handled by CI/CD

## 0-bootstrap

```bash
./0-bootstrap/setup.sh
```

## 1-cicd

1. Install the [Google Cloud Build GitHub App](https://github.com/apps/google-cloud-build), go to app configuration, and copy the numeric ID from the installation URL (`https://github.com/settings/installations/<INSTALLATION_ID>`)
2. Create a classic GitHub PAT with `repo` and `read:user` scopes
3. Run the bash script which will ask for these secret values if not already set:

```bash
./1-cicd/setup.sh
```

## 2-org and 3-projects

Render `backend.tf` and `data.tf` from the `.example` blueprints, then commit and merge to `main` for Cloud Build to apply:

```bash
./2-org/setup.sh
./3-projects/setup.sh
```
