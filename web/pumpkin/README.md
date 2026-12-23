# PumpkinMC Static Management UI

Zero-dependency, zero-build static web UI hosted directly in the dedicated public Cloud Storage bucket (`<project_id>-web`) at:

```text
https://storage.googleapis.com/<project_id>-web/index.html
```

## Runtime Configuration

Do not commit `config.json` to Git (it is ignored via `.gitignore`). Create a local copy from `config.example.json` before uploading:

```bash
cp web/pumpkin/config.example.json /tmp/pumpkin-config.json
```

Populate the values in `/tmp/pumpkin-config.json`:

- `apiBaseUrl`: HTTPS URL of the deployed `pumpkin-manager` Cloud Run service (`https://pumpkin-manager-....run.app`)
- `googleClientId`: Google OAuth 2.0 Web Client ID authorized for origin `https://storage.googleapis.com`
- `serverName`: Display title shown in the header (for example `PumpkinMC`)

## Upload to GCS

Upload assets with explicit `Cache-Control` and `Content-Type` headers so `index.html` and `config.json` revalidate immediately while `app.js` and `styles.css` use short public caching:

```bash
export WEB_BUCKET="<project_id>-web"

gcloud storage cp web/pumpkin/index.html "gs://${WEB_BUCKET}/index.html" \
  --cache-control="no-cache, max-age=0" \
  --content-type="text/html; charset=utf-8"

gcloud storage cp /tmp/pumpkin-config.json "gs://${WEB_BUCKET}/config.json" \
  --cache-control="no-cache, max-age=0" \
  --content-type="application/json; charset=utf-8"

gcloud storage cp web/pumpkin/app.js "gs://${WEB_BUCKET}/app.js" \
  --cache-control="public, max-age=300" \
  --content-type="text/javascript; charset=utf-8"

gcloud storage cp web/pumpkin/styles.css "gs://${WEB_BUCKET}/styles.css" \
  --cache-control="public, max-age=300" \
  --content-type="text/css; charset=utf-8"

rm -f /tmp/pumpkin-config.json
```

## Verification

Confirm anonymous HTTPS reads succeed and `Cache-Control` headers are applied:

```bash
curl -fsSI "https://storage.googleapis.com/${WEB_BUCKET}/index.html" | grep -iE '^(http/|cache-control|content-type):'
curl -fsSI "https://storage.googleapis.com/${WEB_BUCKET}/config.json" | grep -iE '^(http/|cache-control|content-type):'
```

See the full operator and player guide in [docs/runbooks/pumpkin.md](../../docs/runbooks/pumpkin.md).
