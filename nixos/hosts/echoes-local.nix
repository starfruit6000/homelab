{
  networking.hostName = "echoes-local";
  services.rke2.extraFlags = [
    "--tls-san=meddle-local"
    "--tls-san=echoes-local"
  ];
}
