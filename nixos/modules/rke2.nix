{
  lib,
  pkgs,
  ...
}:
let
  # renovate: datasource=github-releases depName=rancher/rke2 extractVersion=^v(?<version>\d+\.\d+)\.\d+\+rke2r\d+$ versioning=semver-coerced
  rke2Minor = "1.37";
in
{
  # Cilium manages Kubernetes networking and L2 announcements directly.
  networking.firewall.enable = false;

  boot.kernel.sysctl = {
    "fs.inotify.max_user_instances" = 8192;
    "fs.inotify.max_user_watches" = 524288;
  };

  environment.systemPackages = with pkgs; [
    kubectl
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
}
