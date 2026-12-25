#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/0-bootstrap"

gcloud config unset project
rm -f "$HOME/.config/gcloud/application_default_credentials.json"

tofu init -lockfile=readonly
tofu apply

if [ ! -f backend.tf ]; then
  STATE_BUCKET=$(tofu output -raw state_bucket)
  sed "s/REPLACE_WITH_STATE_BUCKET/$STATE_BUCKET/" backend.tf.example >backend.tf
  tofu init -lockfile=readonly -migrate-state
fi
