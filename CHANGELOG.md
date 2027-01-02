# Changelog

## [2.4.0](https://github.com/starfruit6000/homelab/compare/v2.2.0...v2.4.0) (2027-01-02)


### ⚠ BREAKING CHANGES

* Removes seaweedfs-operator, s3, copyparty, nfsserver, their associated SeaweedFS and NFS networking resources, pauses the alloy Flux tenant, and removes the money Ansible host configuration.

### Features

* **alloy:** re-enable Alloy with cluster labels, events, and kube-state-metrics ([ef06831](https://github.com/starfruit6000/homelab/commit/ef06831be833692203259eec9edae29c7daf11c4))
* **alloy:** re-enable Alloy with cluster labels, events, and kube-state-metrics ([7a8266a](https://github.com/starfruit6000/homelab/commit/7a8266a858862056df7a54e93792dd70e2af90f8))
* **arr:** generate arr AUTH__APIKEY secrets once with ESO Password ([26e71a4](https://github.com/starfruit6000/homelab/commit/26e71a470f72abca0344fccb98d0afc1fad45e5a))
* **arr:** generate arr AUTH__APIKEY secrets once with ESO Password ([57f963d](https://github.com/starfruit6000/homelab/commit/57f963dcb72ad63e3da83f8a6531105480952638))
* **arr:** generate qBittorrent password with ESO and replace gomplate ([abcbd1c](https://github.com/starfruit6000/homelab/commit/abcbd1c2c9b6e03bd1c6bf1ef73970595fd8b35c))
* **arr:** generate qBittorrent password with ESO and replace gomplate ([fe2363b](https://github.com/starfruit6000/homelab/commit/fe2363b182bd8190050c2abcea1dd9d5b3482c96))
* **cloudflare:** delegate gcp.michalek.sh to Cloud DNS and remove pumpkin records ([563d30d](https://github.com/starfruit6000/homelab/commit/563d30d8786c57716a67a3ef61b7e7ad8fef3c40))
* **cloudflare:** delegate gcp.michalek.sh to Cloud DNS and remove pumpkin records ([d9f46a0](https://github.com/starfruit6000/homelab/commit/d9f46a096332ae3e9c2d907db4667474922591ad))
* **flux:** configure meddle-local primary and animals-local standby workloads ([925a372](https://github.com/starfruit6000/homelab/commit/925a37225ac9ffb6e77ea06a6432c44902bdc7b0))
* **flux:** configure meddle-local primary and animals-local standby workloads ([af72083](https://github.com/starfruit6000/homelab/commit/af72083b1bfd33db3b8cebca8ad334d7a12ad49c))
* **gcp-pumpkin:** add pumpkin-dns-sync Go Cloud Run function and Eventarc infra ([20f5b11](https://github.com/starfruit6000/homelab/commit/20f5b117699414c54d5cd530a8ff89ffee52d876))
* **gcp-pumpkin:** add pumpkin-dns-sync Go Cloud Run function and Eventarc infra ([ff83f78](https://github.com/starfruit6000/homelab/commit/ff83f78f1a89e3744f8b03b106962ffdd057facf))
* **gcp-pumpkin:** add pumpkin-start scale-from-zero Cloud Workflow ([ad489a5](https://github.com/starfruit6000/homelab/commit/ad489a539a0d8e4519909fcb11f43bc852a3ff3e))
* **gcp-pumpkin:** add pumpkin-start scale-from-zero Cloud Workflow ([082aa7f](https://github.com/starfruit6000/homelab/commit/082aa7f0a96edc25dd7ee46a1ad62f9d7c01060c))
* **gcp-pumpkin:** deploy autumn-api Cloud Run status service ([d198ee9](https://github.com/starfruit6000/homelab/commit/d198ee9b3c833512fbea2eda4f2853d24237344c))
* **gcp-pumpkin:** deploy autumn-api Cloud Run status service ([ded8322](https://github.com/starfruit6000/homelab/commit/ded8322d22c4d11b7de898d20903ee90f142d773))
* **gcp-pumpkin:** grant pumpkin-dns-sync Cloud DNS zone IAM in 4-app-infra ([b7525ca](https://github.com/starfruit6000/homelab/commit/b7525cad9b31892c94027bacece47653a7b36774))
* **gcp-pumpkin:** move pumpkin DNS and dns-sync to Cloud DNS ([e51a14a](https://github.com/starfruit6000/homelab/commit/e51a14af86af754e2967bd35552730b9c4cdebf1))
* **gcp-pumpkin:** move pumpkin DNS and dns-sync to Cloud DNS ([ee630ca](https://github.com/starfruit6000/homelab/commit/ee630cad5b1510fb361e6e5b957ab73f7bb7e0aa))
* **gcp:** add custom storageObjectsLister role in 0-bootstrap ([bfc7102](https://github.com/starfruit6000/homelab/commit/bfc71028ef156c0b465b13b2e4a4d3d663109d1e))
* **gcp:** add custom storageObjectsLister role in 0-bootstrap ([02103dd](https://github.com/starfruit6000/homelab/commit/02103dd2ae472441a7be0617a8fb9a0fe4008728))
* **gcp:** add infra setup scripts ([3127232](https://github.com/starfruit6000/homelab/commit/31272326c3ff6492102d3dc932cee4be4aa53309))
* **gcp:** add minimal Pumpkin GKE Autopilot OpenTofu stack ([17108fe](https://github.com/starfruit6000/homelab/commit/17108fed3388cfda40336bddb850920b5d9ee01c))
* **gcp:** add minimal Pumpkin GKE Autopilot OpenTofu stack ([58ad9a5](https://github.com/starfruit6000/homelab/commit/58ad9a534a48dc1264f872a24bebdc8d69c14ccf))
* **gcp:** add organization policies and folder structure ([47851ae](https://github.com/starfruit6000/homelab/commit/47851aee2550bce1bc67a9e4dd4c968f9bc4e5a6))
* **gcp:** add pumpkin project and org policy guardrails ([d332ddc](https://github.com/starfruit6000/homelab/commit/d332ddc83fdf340dbf45f960f1337229c2dc7fc3))
* **gcp:** add pumpkin project and org policy guardrails ([7d6d3fb](https://github.com/starfruit6000/homelab/commit/7d6d3fbbe857be20c165b403c2d2aae2675a15b0))
* **gcp:** add velero app projects ([c5dbb13](https://github.com/starfruit6000/homelab/commit/c5dbb133052350ce037fa3676f218562690cc5be))
* **gcp:** create gcp.michalek.sh Cloud DNS zone and subdomain IAM ([ffdbd1c](https://github.com/starfruit6000/homelab/commit/ffdbd1c8e79e1c50d70190fbd051fd028679348e))
* **gcp:** create gcp.michalek.sh Cloud DNS zone and subdomain IAM ([7f66448](https://github.com/starfruit6000/homelab/commit/7f66448db9c5decd60d57d637bcb307f22cf6b74))
* **gcp:** deploy 0-bootstrap and 1-cicd stages ([9e2953a](https://github.com/starfruit6000/homelab/commit/9e2953acad0f85f6ff8f8edf81d388b63ab2ee03))
* **gcp:** deploy gcp foundation ([347cb4e](https://github.com/starfruit6000/homelab/commit/347cb4e14885717859858f738942b8c6f5f9211c))
* **gcp:** deploy gcp foundation ([6f34cf6](https://github.com/starfruit6000/homelab/commit/6f34cf6cac7ec08db878cbf2b9c24de9996ca11f))
* **gcp:** enable Cloud DNS and Site Verification in cft-seed-8bf8 ([4d6b7bf](https://github.com/starfruit6000/homelab/commit/4d6b7bf07b93b7e865ee4e6d2a5edd4cfeecb4a6))
* **gcp:** enable Cloud DNS API and roles/dns.admin in cft-seed-8bf8 ([5b3f591](https://github.com/starfruit6000/homelab/commit/5b3f591d586b0190c4e7e89763448a7ac8bbcc99))
* **gcp:** enable Cloud Functions, Eventarc, Pub/Sub, and Secret Manager for pumpkin ([ee750d6](https://github.com/starfruit6000/homelab/commit/ee750d607c59cb0c5cd012b62f6a5cc0f9923a5f))
* **gcp:** enable Cloud Functions, Eventarc, Pub/Sub, and Secret Manager for pumpkin ([f7f9dd5](https://github.com/starfruit6000/homelab/commit/f7f9dd5a75d43639a0db994e1d94e4f723f8b9d4))
* **gcp:** enable Firestore API and datastore.owner for pumpkin project ([0425774](https://github.com/starfruit6000/homelab/commit/0425774e3f665ba61f09ce4d42a53c4dd3debdb4))
* **gcp:** enable Firestore API and datastore.owner for pumpkin project ([f64bedf](https://github.com/starfruit6000/homelab/commit/f64bedf6b8f42585e4fb41f8488d0be0da4b3ed6))
* **gcp:** enable siteverification API and self tokenCreator for org-terraform ([4c4340e](https://github.com/starfruit6000/homelab/commit/4c4340e7c7c7f8d6ce5924bad03b8b00a453bd46))
* **gcp:** grant org-level roles/viewer to organization admins ([9ab882e](https://github.com/starfruit6000/homelab/commit/9ab882ebef30ab64e7a8be8bdaae8c479c4063af))
* **gcp:** grant org-level roles/viewer to organization admins ([53787ec](https://github.com/starfruit6000/homelab/commit/53787ec5b2f26bd4727b7f66aa57a4d86c5da4e8))
* **gcp:** grant read-only org IAM to gcp-developers in 2-org ([e1aaf9f](https://github.com/starfruit6000/homelab/commit/e1aaf9fdf94fa97f60801be4d821d284ff04890b))
* **gcp:** grant read-only org IAM to gcp-developers in 2-org ([6a2016c](https://github.com/starfruit6000/homelab/commit/6a2016c2ac14ee46576a6336f1a39acbecb2a3e4))
* **gcp:** migrate to new GCP org ([1b27abe](https://github.com/starfruit6000/homelab/commit/1b27abe44ae91688d4a9786d5c76b2bf741857db))
* **gcp:** migrate to new GCP org ([7603581](https://github.com/starfruit6000/homelab/commit/7603581088f1e1547db2f7a0e151de47aad5d899))
* **gcp:** move app CI/CD triggers and plan buckets into each app project ([1031d9a](https://github.com/starfruit6000/homelab/commit/1031d9a62787b85e8101187dd836f2b54cb62686))
* **gcp:** move app CI/CD triggers and plan buckets into each app project ([e86cc8f](https://github.com/starfruit6000/homelab/commit/e86cc8f54ccb87a1af87a0bb19ccdd7041bfe167))
* **gcp:** provision Velero buckets and per-cluster federation ([910fae0](https://github.com/starfruit6000/homelab/commit/910fae07d675e25494fd51f5450c938de7306bd2))
* **gcp:** provision Velero buckets and per-cluster federation ([a767800](https://github.com/starfruit6000/homelab/commit/a76780064f9f7d96a8431aca76a338c1440867c9)), refs [#133](https://github.com/starfruit6000/homelab/issues/133)
* **gcp:** setup Cloud Build triggers for infra ([bfd0266](https://github.com/starfruit6000/homelab/commit/bfd0266c30ec728814c45ac2480edc5837487ca0))
* **nix:** disable root SSH login and use gorgonzola5000 in runbooks ([341433f](https://github.com/starfruit6000/homelab/commit/341433f34995656e1802098940aedc381aae7aac))
* **nix:** disable root SSH login and use gorgonzola5000 in runbooks ([11c9695](https://github.com/starfruit6000/homelab/commit/11c96958acd1483bc3184290461363e9f727a2e9))
* **nix:** give local RKE2 VMs persistent encrypted ZFS storage ([8b57608](https://github.com/starfruit6000/homelab/commit/8b576081c5cf5528a734fa571eb536cff2449e0f))
* **nix:** port Ansible host roles to NixOS modules ([4f44bf3](https://github.com/starfruit6000/homelab/commit/4f44bf3a66aa2335d7c98af920705c2760d6b24f))
* **nix:** set default KUBECONFIG and wheel group access on RKE2 nodes ([392a46c](https://github.com/starfruit6000/homelab/commit/392a46cf27bf34e6763335a4b052496ba9bd8e42))
* **nix:** set default KUBECONFIG and wheel group access on RKE2 nodes ([a6e3a1f](https://github.com/starfruit6000/homelab/commit/a6e3a1f03df90247579de7399e8f71451d28ede5))
* **opentofu:** move homelab states from GitLab to dedicated GCS bucket ([d28d84c](https://github.com/starfruit6000/homelab/commit/d28d84c66cbb02ff6d4ab6813206a45cd53a2738))
* **opentofu:** move homelab states from GitLab to dedicated GCS bucket ([02c1266](https://github.com/starfruit6000/homelab/commit/02c1266326f4d3561a16b417674be4065137117b))
* **pumpkin:** expose NodePort 30565 with upstream images and SRV record ([69e0a0c](https://github.com/starfruit6000/homelab/commit/69e0a0c874502a353d26324fd7d946e8403c9961))
* **pumpkin:** expose NodePort 30565 with upstream images and SRV record ([3995892](https://github.com/starfruit6000/homelab/commit/3995892444bced1bc6ce22b2797d2aa025192c3a))
* **velero:** configure GCS backend with WIF and OpenEBS CSI snapshots ([d8ad766](https://github.com/starfruit6000/homelab/commit/d8ad7666e4d00ddbb61ae36640030f4d86169ae1))
* **velero:** configure GCS backend with WIF and OpenEBS CSI snapshots ([49d8c70](https://github.com/starfruit6000/homelab/commit/49d8c70c19df2548bcc1b03f68cef7d20fe058a7))


### Bug Fixes

* **gcp-pumpkin:** add userinfo.email scope to pumpkin-start token ([b06692e](https://github.com/starfruit6000/homelab/commit/b06692e69679441a7f2c7b2945a3b7d635f9d1a3))
* **gcp-pumpkin:** add userinfo.email scope to pumpkin-start token ([c49ea95](https://github.com/starfruit6000/homelab/commit/c49ea953fcc0398874c4794e5bfa4a25c8b22c0d))
* **gcp-pumpkin:** fetch Autopilot node ExternalIP from Kubernetes API in dns_sync ([e89a6f5](https://github.com/starfruit6000/homelab/commit/e89a6f51046f695bdb8419061bd77bcd972fa498))
* **gcp-pumpkin:** fetch Autopilot node ExternalIP from Kubernetes API in dns_sync ([1e1dbe2](https://github.com/starfruit6000/homelab/commit/1e1dbe20e29e7cd8ca49d51d30c59d82ca9f2ba7))
* **gcp-pumpkin:** fix Cloud Workflows syntax in dns_sync.yaml ([11ab8d6](https://github.com/starfruit6000/homelab/commit/11ab8d68111af17a5e9c2ae6bc7c7dddee9b5e0b))
* **gcp-pumpkin:** fix for-loop indentation and empty map literal in dns_sync.yaml ([e5f3283](https://github.com/starfruit6000/homelab/commit/e5f328385109c56d17a75c4016504810ae54d05e))
* **gcp-pumpkin:** fix world-import UID permissions and prefer c4a Axion nodes ([5f9fe45](https://github.com/starfruit6000/homelab/commit/5f9fe45b71f23abbbc87418ff569cfee6836aa11))
* **gcp-pumpkin:** fix world-import UID permissions and prefer c4a Axion nodes ([988471d](https://github.com/starfruit6000/homelab/commit/988471d229627824852a3fb07ee041411f38fe63))
* **gcp-pumpkin:** pre-create PAP-enforced gcf-v2-sources staging bucket ([1330a69](https://github.com/starfruit6000/homelab/commit/1330a69b7c45e9841f35229ecef364617c3a972a))
* **gcp-pumpkin:** pre-create PAP-enforced gcf-v2-sources staging bucket ([ff60dc4](https://github.com/starfruit6000/homelab/commit/ff60dc49e67d7d3646c9ae0acc0de49b803e5c48))
* **gcp-pumpkin:** unify pumpkin and world-import on UID 65534 and simplify rsync ([ce23682](https://github.com/starfruit6000/homelab/commit/ce2368222f89141a91b5c579cebe74104f2e6954))
* **gcp-pumpkin:** unify pumpkin and world-import on UID 65534 and simplify rsync ([8a0e9ef](https://github.com/starfruit6000/homelab/commit/8a0e9ef56dafb5b0fbf00f42bf7dd6e2ea526402))
* **gcp:** bind storageObjectsLister on state bucket for app deployers ([7b88c77](https://github.com/starfruit6000/homelab/commit/7b88c77e6daeeb41a1ed2d17e02b2e07f69bfdbe))
* **gcp:** bind storageObjectsLister on state bucket for app deployers ([889becf](https://github.com/starfruit6000/homelab/commit/889becff9ec4300f27452cca14d4bedbff03db0e))
* **gcp:** delegate per-project child Cloud DNS zones to enforce subdomain boundary ([3afa451](https://github.com/starfruit6000/homelab/commit/3afa4518539f0b6b02ae0c66f27cf9cf6b6fe755))
* **gcp:** grant only roles/storage.objectUser on homelab tfstate bucket ([b9544bd](https://github.com/starfruit6000/homelab/commit/b9544bd79f217e2df905058e436630cf680ab1fd))
* **gcp:** grant org admins cloudbuild.builds.editor on app projects ([64c31d0](https://github.com/starfruit6000/homelab/commit/64c31d06f0bb772cc42ee7a2a55bf9458b907ca2))
* **gcp:** grant org admins cloudbuild.builds.editor on app projects ([6bd5229](https://github.com/starfruit6000/homelab/commit/6bd52294d8887ec2c0dc6efcb7054e0b52f03a8a))
* **gcp:** grant org admins cloudbuild.connectionViewer on app projects ([3798c8e](https://github.com/starfruit6000/homelab/commit/3798c8e9183315ee5d72b86c30d34cf4d311a760))
* **gcp:** grant org admins cloudbuild.connectionViewer on app projects ([4b26375](https://github.com/starfruit6000/homelab/commit/4b26375bdd39c7bfa2eec38b56f874c6785226fe))
* **gcp:** import default organization policies in 2-org ([3d51cbf](https://github.com/starfruit6000/homelab/commit/3d51cbfd82c1cbaa6ed91423d1cc3b3874343ee5))
* **gcp:** import default organization policies in 2-org ([bffbb60](https://github.com/starfruit6000/homelab/commit/bffbb60137b850e69671f00cb894c9140d316d51))
* **gcp:** manage pumpkin-dns-sync SA in 3-projects before zone IAM binding ([ea591ac](https://github.com/starfruit6000/homelab/commit/ea591aca1077159d5a50c379a8dd03974054afbb))
* **gcp:** restore the deployed OpenTofu stacks and Pumpkin cluster ([da102e1](https://github.com/starfruit6000/homelab/commit/da102e1f29b4183d34d4057a1d692fb5a11cb312))
* **pumpkin:** move GKE to europe-west3, grant org admins GKE admin, fix HPA cold start ([f593a7d](https://github.com/starfruit6000/homelab/commit/f593a7dd7cf78210c275ef402f10583ed116a471))
* **pumpkin:** move GKE to europe-west3, grant org admins GKE admin, fix HPA cold start ([e8e0545](https://github.com/starfruit6000/homelab/commit/e8e0545a93182140814af76d0f1938b49ad4ff6b))
* **pumpkin:** use cp -r instead of cp -a during import ([f56b0bc](https://github.com/starfruit6000/homelab/commit/f56b0bc94765e58421735e0db56fb1cf2037819c))
* **pumpkin:** use cp -r instead of cp -a during import ([230c713](https://github.com/starfruit6000/homelab/commit/230c7134af9ed048dcd4bab2a63fd35e30b71d9c))


### Code Refactoring

* **gcp-pumpkin:** consume pumpkin-dns-sync SA from 3-projects with removed block ([c479189](https://github.com/starfruit6000/homelab/commit/c479189b70b8b3581dc9e9ea0c044bfe9780690f))
* **gcp-pumpkin:** impersonate project dns-writer SA against single gcp.michalek.sh zone ([2513c9a](https://github.com/starfruit6000/homelab/commit/2513c9aab4697347f01b77f699b34d15116fa01a))
* **gcp-pumpkin:** remove Cloudflare Tunnel and WARP dependency ([9ce8cf7](https://github.com/starfruit6000/homelab/commit/9ce8cf7c4c2bc4f0e71a9f50116bcf7c5d802d1a))
* **gcp-pumpkin:** remove Cloudflare Tunnel sidecar and WARP dependency ([dfd5224](https://github.com/starfruit6000/homelab/commit/dfd52248a26bbce455821ea7426e6c767bf3c020))
* **gcp-pumpkin:** simplify dns_sync workflow via pod node check and single patch ([4a1078e](https://github.com/starfruit6000/homelab/commit/4a1078ecef9429e735087c54bad1483041c5486e))
* **gcp-pumpkin:** switch pumpkin-dns-sync to Cloud Workflows ([325a65e](https://github.com/starfruit6000/homelab/commit/325a65e89a3d45bb8f7bab7f4f7294b0ae212f92))
* **gcp-pumpkin:** switch pumpkin-dns-sync to Cloud Workflows ([d41306d](https://github.com/starfruit6000/homelab/commit/d41306d8a8607b7c6fc39629b26e5626a3528c39))
* **gcp-pumpkin:** target delegated mc.gcp.michalek.sh child Cloud DNS zone ([8b60e1e](https://github.com/starfruit6000/homelab/commit/8b60e1e7cd22802b2287159e90122547d428e436))
* **gcp:** delegate Cloud DNS zone IAM granting to app deployer SAs ([adb1500](https://github.com/starfruit6000/homelab/commit/adb150098590335fb0c26af90c7598306f788705))
* **gcp:** keep single gcp.michalek.sh zone with per-project dns-writer SA ([931ada4](https://github.com/starfruit6000/homelab/commit/931ada45807268aa211ce5036d49bb05b6fa2b5c))
* **gcp:** merge subdomain DNS zone IAM members into single for_each ([c84952f](https://github.com/starfruit6000/homelab/commit/c84952f8a4feaf4e73a6ba5419e9254ef2d5b4c9))
* **k8s:** simplify ZFS dataset layout to tank/v3 and single StorageClass ([02f8294](https://github.com/starfruit6000/homelab/commit/02f82949ddaf2bf68383bdcec644d1f3d59689b0))
* remove retired k8s workloads, pause alloy, and drop money host ([60f311b](https://github.com/starfruit6000/homelab/commit/60f311bda73ba1bf247534521a16166cac7327c9))
* remove SOPS from Kubernetes and NixOS configs ([6445418](https://github.com/starfruit6000/homelab/commit/644541807906ac64b7481613a5b1a08ec030763c))
* remove SOPS from Kubernetes and NixOS configs ([6f9113e](https://github.com/starfruit6000/homelab/commit/6f9113e2fe16235a7e3bb867cb1678581947fe13))

## [2.2.0](https://github.com/starfruit6000/homelab/compare/v2.1.2...v2.2.0) (2026-12-15)


### Features

* **nix:** add root flake.nix for pinned NixOS configs and devShell ([d0837a8](https://github.com/starfruit6000/homelab/commit/d0837a83e4405b7a05eb35c1828fa085ca71f85e))
* **nix:** add root flake.nix for pinned NixOS configs and devShell ([875be9d](https://github.com/starfruit6000/homelab/commit/875be9de56dda8c04c7f64a80fa744c84ca21b35)), closes [#97](https://github.com/starfruit6000/homelab/issues/97)


### Code Refactoring

* **nix:** drop VM guest profile from homelab -local hosts ([bccc9e8](https://github.com/starfruit6000/homelab/commit/bccc9e8b02c8d5e05de74b6adabaf74267df6862))
