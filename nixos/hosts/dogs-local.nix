{
  networking.hostName = "dogs-local";
  networking.hostId = "6b55b852";

  services.rke2.extraFlags = [
    "--tls-san=animals-local"
    "--tls-san=dogs-local"
  ];
}
