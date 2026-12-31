## GNOME Keyring state passphrase

OpenTofu reads the state encryption passphrase from GNOME Keyring through its
external key provider. Store it once:

```sh
secret-tool store \
  --label='Homelab Grafana Cloud OpenTofu state passphrase' \
  service opentofu account homelab-grafana-cloud-state
```

GNOME login keyring must be unlocked when running OpenTofu.

The GCS backend (`cft-seed-8bf8-homelab-tfstate`, prefix `grafana-cloud`) is declared in `providers.tf`. Authenticate with GCP ADC before running OpenTofu:

```sh
gcloud auth application-default login
tofu init
tofu plan
tofu apply
```
