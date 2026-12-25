#!/usr/bin/env bash
set -euo pipefail
shopt -s globstar nullglob

cd "$(dirname "$0")"

STATE_BUCKET=$(tofu -chdir=0-bootstrap output -raw state_bucket)

for FILE in **/*.tf.example; do
  case "$FILE" in
    0-bootstrap/* | 1-cicd/*) continue ;;
  esac
  sed "s/REPLACE_WITH_STATE_BUCKET/$STATE_BUCKET/" "$FILE" >"${FILE%.example}"
done
