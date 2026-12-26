{
  config,
  lib,
  pkgs,
  ...
}:
let
  # renovate: datasource=github-releases depName=rancher/rke2 extractVersion=^v(?<version>\d+\.\d+)\.\d+\+rke2r\d+$ versioning=semver-coerced
  rke2Minor = "1.37";

  fluxSystemDir = ../../kubernetes/fleet/clusters/${config.homelab.cluster}/flux-system;

  bootstrapFlux = pkgs.writeShellApplication {
    name = "bootstrap-flux";
    runtimeInputs = with pkgs; [
      kubectl
      kubernetes-helm
    ];
    text = ''
      export KUBECONFIG="''${KUBECONFIG:-/etc/rancher/rke2/rke2.yaml}"

      kubectl create namespace flux-system --dry-run=client -o yaml | kubectl apply -f -

      if [ ! -t 0 ]; then
        secret_yaml="$(cat)"
        if [ -n "$secret_yaml" ]; then
          printf '%s\n' "$secret_yaml" | kubectl -n flux-system apply -f -
          unset secret_yaml
        fi
      fi

      if ! kubectl -n flux-system get secret flux-sops >/dev/null 2>&1; then
        if [ ! -t 0 ]; then
          echo "flux-system/flux-sops secret is missing; pipe decrypted flux-secret.yaml via stdin or run interactively." >&2
          exit 1
        fi
        age_key="$(systemd-ask-password "Flux SOPS age private key")"
        kubectl -n flux-system create secret generic flux-sops \
          --from-literal="age.agekey=$age_key" \
          --dry-run=client -o yaml | kubectl apply -f -
        unset age_key
      fi

      if ! kubectl -n flux-system get deployment flux-operator >/dev/null 2>&1; then
        helm upgrade --install flux-operator oci://ghcr.io/controlplaneio-fluxcd/charts/flux-operator \
          --namespace flux-system \
          --values "${fluxSystemDir}/flux-operator-values.yaml" \
          --wait
      fi

      kubectl apply -f "${fluxSystemDir}/flux-instance.yaml"
    '';
  };
in
{
  options.homelab.cluster = lib.mkOption {
    type = lib.types.str;
    description = "Flux fleet cluster name under kubernetes/fleet/clusters.";
  };

  config = {
    # Cilium manages Kubernetes networking and L2 announcements directly.
    networking.firewall.enable = false;

    boot.kernel.sysctl = {
      "fs.inotify.max_user_instances" = 8192;
      "fs.inotify.max_user_watches" = 524288;
    };

    environment.systemPackages = [
      pkgs.kubectl
      bootstrapFlux
    ];

    services.rke2 = {
      enable = true;
      role = "server";
      package = pkgs.${"rke2_${lib.replaceStrings [ "." ] [ "_" ] rke2Minor}"};
      cni = "cilium";
      disable = [
        "rke2-ingress-nginx"
        "rke2-traefik"
      ];
      extraFlags = [ "--disable-kube-proxy" ];
      manifests.cilium.content = {
        apiVersion = "helm.cattle.io/v1";
        kind = "HelmChartConfig";
        metadata = {
          name = "rke2-cilium";
          namespace = "kube-system";
        };
        spec.valuesContent = builtins.toJSON {
          hubble = {
            enabled = true;
            relay.enabled = true;
            ui.enabled = true;
          };
          kubeProxyReplacement = true;
          k8sServiceHost = "localhost";
          k8sServicePort = "6443";
          l2announcements.enabled = true;
          k8sClientRateLimit = {
            qps = 15;
            burst = 30;
          };
        };
      };
    };
  };
}
