{ fluxCluster, pkgs, ... }:

let
  manifests = ../kubernetes/fleet/clusters + "/${fluxCluster}/flux-system";
in
{
  systemd.services.flux-bootstrap = {
    description = "Bootstrap Flux for ${fluxCluster}";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" "rke2-server.service" ];
    requires = [ "rke2-server.service" ];
    unitConfig.StartLimitIntervalSec = 0;

    path = with pkgs; [ kubectl kubernetes-helm ];
    environment.KUBECONFIG = "/etc/rancher/rke2/rke2.yaml";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = "30s";
      StandardOutput = "journal+console";
      StandardError = "journal+console";
    };

    script = ''
      kubectl wait --for=condition=Ready node --all --timeout=10m

      # Flux manages the Helm release once the fleet has reconciled it.
      if ! kubectl -n flux-system get deployment flux-operator >/dev/null 2>&1; then
        helm upgrade --install flux-operator \
          oci://ghcr.io/controlplaneio-fluxcd/charts/flux-operator \
          --namespace flux-system --create-namespace --wait --timeout 5m
      fi

      kubectl wait --for=condition=Established \
        crd/fluxinstances.fluxcd.controlplane.io --timeout=2m

      secret=/tmp/shared/${fluxCluster}-flux-secret.yaml
      if [ -s "$secret" ]; then
        kubectl -n flux-system apply --server-side -f "$secret"
      fi

      # Start reconciliation even while RKE2 is still installing the Gateway API CRDs.
      kubectl apply --server-side -f ${manifests}/flux-instance.yaml
      kubectl wait --for=condition=Established \
        crd/ocirepositories.source.toolkit.fluxcd.io \
        crd/helmreleases.helm.toolkit.fluxcd.io \
        crd/httproutes.gateway.networking.k8s.io --timeout=5m
      kubectl apply --server-side -k ${manifests}
    '';
  };
}
