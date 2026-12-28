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

    environment.variables.KUBECONFIG = "/etc/rancher/rke2/rke2.yaml";

    security.sudo.extraConfig = ''
      Defaults env_keep += "KUBECONFIG"
    '';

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
      extraFlags = [
        "--disable-kube-proxy"
        "--write-kubeconfig-mode=0640"
        "--write-kubeconfig-group=wheel"
      ];
      manifests.cilium.content = {
        apiVersion = "helm.cattle.io/v1";
        kind = "HelmChartConfig";
        metadata = {
          name = "rke2-cilium";
          namespace = "kube-system";
        };
        spec.valuesContent = builtins.toJSON {
          # A second operator cannot bind the same host ports on a single node.
          operator.replicas = 1;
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
