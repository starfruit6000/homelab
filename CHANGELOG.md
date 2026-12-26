# Changelog

## [3.0.0](https://github.com/starfruit6000/homelab/compare/v2.2.0...v3.0.0) (2026-12-26)


### ⚠ BREAKING CHANGES

* Removes seaweedfs-operator, s3, copyparty, nfsserver, their associated SeaweedFS and NFS networking resources, pauses the alloy Flux tenant, and removes the money Ansible host configuration.

### Features

* **gcp:** add custom storageObjectsLister role in 0-bootstrap ([bfc7102](https://github.com/starfruit6000/homelab/commit/bfc71028ef156c0b465b13b2e4a4d3d663109d1e))
* **gcp:** add custom storageObjectsLister role in 0-bootstrap ([02103dd](https://github.com/starfruit6000/homelab/commit/02103dd2ae472441a7be0617a8fb9a0fe4008728))
* **gcp:** add infra setup scripts ([3127232](https://github.com/starfruit6000/homelab/commit/31272326c3ff6492102d3dc932cee4be4aa53309))
* **gcp:** add organization policies and folder structure ([47851ae](https://github.com/starfruit6000/homelab/commit/47851aee2550bce1bc67a9e4dd4c968f9bc4e5a6))
* **gcp:** add velero app projects ([c5dbb13](https://github.com/starfruit6000/homelab/commit/c5dbb133052350ce037fa3676f218562690cc5be))
* **gcp:** deploy 0-bootstrap and 1-cicd stages ([9e2953a](https://github.com/starfruit6000/homelab/commit/9e2953acad0f85f6ff8f8edf81d388b63ab2ee03))
* **gcp:** deploy gcp foundation ([347cb4e](https://github.com/starfruit6000/homelab/commit/347cb4e14885717859858f738942b8c6f5f9211c))
* **gcp:** deploy gcp foundation ([6f34cf6](https://github.com/starfruit6000/homelab/commit/6f34cf6cac7ec08db878cbf2b9c24de9996ca11f))
* **gcp:** grant read-only org IAM to gcp-developers in 2-org ([e1aaf9f](https://github.com/starfruit6000/homelab/commit/e1aaf9fdf94fa97f60801be4d821d284ff04890b))
* **gcp:** grant read-only org IAM to gcp-developers in 2-org ([6a2016c](https://github.com/starfruit6000/homelab/commit/6a2016c2ac14ee46576a6336f1a39acbecb2a3e4))
* **gcp:** migrate to new GCP org ([1b27abe](https://github.com/starfruit6000/homelab/commit/1b27abe44ae91688d4a9786d5c76b2bf741857db))
* **gcp:** migrate to new GCP org ([7603581](https://github.com/starfruit6000/homelab/commit/7603581088f1e1547db2f7a0e151de47aad5d899))
* **gcp:** move app CI/CD triggers and plan buckets into each app project ([1031d9a](https://github.com/starfruit6000/homelab/commit/1031d9a62787b85e8101187dd836f2b54cb62686))
* **gcp:** move app CI/CD triggers and plan buckets into each app project ([e86cc8f](https://github.com/starfruit6000/homelab/commit/e86cc8f54ccb87a1af87a0bb19ccdd7041bfe167))
* **gcp:** provision Velero buckets and per-cluster federation ([910fae0](https://github.com/starfruit6000/homelab/commit/910fae07d675e25494fd51f5450c938de7306bd2))
* **gcp:** provision Velero buckets and per-cluster federation ([a767800](https://github.com/starfruit6000/homelab/commit/a76780064f9f7d96a8431aca76a338c1440867c9)), refs [#133](https://github.com/starfruit6000/homelab/issues/133)
* **gcp:** setup Cloud Build triggers for infra ([bfd0266](https://github.com/starfruit6000/homelab/commit/bfd0266c30ec728814c45ac2480edc5837487ca0))
* **nix:** give local RKE2 VMs persistent encrypted ZFS storage ([8b57608](https://github.com/starfruit6000/homelab/commit/8b576081c5cf5528a734fa571eb536cff2449e0f))
* **nix:** port Ansible host roles to NixOS modules ([4f44bf3](https://github.com/starfruit6000/homelab/commit/4f44bf3a66aa2335d7c98af920705c2760d6b24f))
* **velero:** configure GCS backend with WIF and OpenEBS CSI snapshots ([d8ad766](https://github.com/starfruit6000/homelab/commit/d8ad7666e4d00ddbb61ae36640030f4d86169ae1))
* **velero:** configure GCS backend with WIF and OpenEBS CSI snapshots ([49d8c70](https://github.com/starfruit6000/homelab/commit/49d8c70c19df2548bcc1b03f68cef7d20fe058a7))


### Bug Fixes

* **gcp:** bind storageObjectsLister on state bucket for app deployers ([7b88c77](https://github.com/starfruit6000/homelab/commit/7b88c77e6daeeb41a1ed2d17e02b2e07f69bfdbe))
* **gcp:** bind storageObjectsLister on state bucket for app deployers ([889becf](https://github.com/starfruit6000/homelab/commit/889becff9ec4300f27452cca14d4bedbff03db0e))
* **gcp:** grant org admins cloudbuild.builds.editor on app projects ([64c31d0](https://github.com/starfruit6000/homelab/commit/64c31d06f0bb772cc42ee7a2a55bf9458b907ca2))
* **gcp:** grant org admins cloudbuild.builds.editor on app projects ([6bd5229](https://github.com/starfruit6000/homelab/commit/6bd52294d8887ec2c0dc6efcb7054e0b52f03a8a))
* **gcp:** grant org admins cloudbuild.connectionViewer on app projects ([3798c8e](https://github.com/starfruit6000/homelab/commit/3798c8e9183315ee5d72b86c30d34cf4d311a760))
* **gcp:** grant org admins cloudbuild.connectionViewer on app projects ([4b26375](https://github.com/starfruit6000/homelab/commit/4b26375bdd39c7bfa2eec38b56f874c6785226fe))
* **gcp:** import default organization policies in 2-org ([3d51cbf](https://github.com/starfruit6000/homelab/commit/3d51cbfd82c1cbaa6ed91423d1cc3b3874343ee5))
* **gcp:** import default organization policies in 2-org ([bffbb60](https://github.com/starfruit6000/homelab/commit/bffbb60137b850e69671f00cb894c9140d316d51))
* **gcp:** restore the deployed OpenTofu stacks and Pumpkin cluster ([da102e1](https://github.com/starfruit6000/homelab/commit/da102e1f29b4183d34d4057a1d692fb5a11cb312))


### Code Refactoring

* **k8s:** simplify ZFS dataset layout to tank/v3 and single StorageClass ([02f8294](https://github.com/starfruit6000/homelab/commit/02f82949ddaf2bf68383bdcec644d1f3d59689b0))
* remove retired k8s workloads, pause alloy, and drop money host ([60f311b](https://github.com/starfruit6000/homelab/commit/60f311bda73ba1bf247534521a16166cac7327c9))

## [2.2.0](https://github.com/starfruit6000/homelab/compare/v2.1.2...v2.2.0) (2026-12-15)


### Features

* **nix:** add root flake.nix for pinned NixOS configs and devShell ([d0837a8](https://github.com/starfruit6000/homelab/commit/d0837a83e4405b7a05eb35c1828fa085ca71f85e))
* **nix:** add root flake.nix for pinned NixOS configs and devShell ([875be9d](https://github.com/starfruit6000/homelab/commit/875be9de56dda8c04c7f64a80fa744c84ca21b35)), closes [#97](https://github.com/starfruit6000/homelab/issues/97)


### Code Refactoring

* **nix:** drop VM guest profile from homelab -local hosts ([bccc9e8](https://github.com/starfruit6000/homelab/commit/bccc9e8b02c8d5e05de74b6adabaf74267df6862))
