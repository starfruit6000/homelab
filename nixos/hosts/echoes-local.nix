{
  networking.hostName = "echoes-local";
  networking.hostId = "e7fe6144";

  services.rke2.extraFlags = [
    "--tls-san=meddle-local"
    "--tls-san=echoes-local"
  ];
}
