# Changelog

## [2.3.0](https://github.com/starfruit6000/homelab/compare/v2.2.0...v2.3.0) (2026-12-19)


### Features

* **gcp:** provision Velero buckets and per-cluster federation ([910fae0](https://github.com/starfruit6000/homelab/commit/910fae07d675e25494fd51f5450c938de7306bd2))
* **gcp:** provision Velero buckets and per-cluster federation ([a767800](https://github.com/starfruit6000/homelab/commit/a76780064f9f7d96a8431aca76a338c1440867c9)), refs [#133](https://github.com/starfruit6000/homelab/issues/133)
* **nix:** give local RKE2 VMs persistent encrypted ZFS storage ([8b57608](https://github.com/starfruit6000/homelab/commit/8b576081c5cf5528a734fa571eb536cff2449e0f))
* **nix:** port Ansible host roles to NixOS modules ([4f44bf3](https://github.com/starfruit6000/homelab/commit/4f44bf3a66aa2335d7c98af920705c2760d6b24f))


### Bug Fixes

* **gcp:** restore the deployed OpenTofu stacks and Pumpkin cluster ([da102e1](https://github.com/starfruit6000/homelab/commit/da102e1f29b4183d34d4057a1d692fb5a11cb312))


### Code Refactoring

* **k8s:** simplify ZFS dataset layout to tank/v3 and single StorageClass ([02f8294](https://github.com/starfruit6000/homelab/commit/02f82949ddaf2bf68383bdcec644d1f3d59689b0))

## [2.2.0](https://github.com/starfruit6000/homelab/compare/v2.1.2...v2.2.0) (2026-12-15)


### Features

* **nix:** add root flake.nix for pinned NixOS configs and devShell ([d0837a8](https://github.com/starfruit6000/homelab/commit/d0837a83e4405b7a05eb35c1828fa085ca71f85e))
* **nix:** add root flake.nix for pinned NixOS configs and devShell ([875be9d](https://github.com/starfruit6000/homelab/commit/875be9de56dda8c04c7f64a80fa744c84ca21b35)), closes [#97](https://github.com/starfruit6000/homelab/issues/97)


### Code Refactoring

* **nix:** drop VM guest profile from homelab -local hosts ([bccc9e8](https://github.com/starfruit6000/homelab/commit/bccc9e8b02c8d5e05de74b6adabaf74267df6862))
