{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homelab.rke2;
in
{
  options.homelab.rke2 = {
    enable = lib.mkEnableOption "RKE2 Kubernetes server with Cilium CNI";
  };

  config = lib.mkIf cfg.enable {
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
      package = pkgs.rke2_1_37;
      cni = "cilium";
      disable = [ "rke2-ingress-nginx" ];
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
