#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

STATE_BUCKET=$(tofu -chdir=../0-bootstrap output -raw state_bucket)

for FILE in *.tf.example; do
  sed "s/REPLACE_WITH_STATE_BUCKET/$STATE_BUCKET/" "$FILE" >"${FILE%.example}"
done
