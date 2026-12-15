{
  networking.hostName = "dogs-local";
  homelab.osDisk = "/dev/vda";
  services.rke2.extraFlags = [
    "--tls-san=animals-local"
    "--tls-san=dogs-local"
  ];
}
