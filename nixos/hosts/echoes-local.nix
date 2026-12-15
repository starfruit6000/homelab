{
  networking.hostName = "echoes-local";
  homelab.osDisk = "/dev/vda";
  services.rke2.extraFlags = [
    "--tls-san=meddle-local"
    "--tls-san=echoes-local"
  ];
}
