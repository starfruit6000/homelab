{
  imports = [ ../profiles/bare-metal.nix ];

  networking.hostName = "dogs";
  networking.hostId = "23bcd2d8";
  homelab.cluster = "animals";

  homelab.dac = {
    enable = true;
    nic = "enp4s0f1";
    ipv6 = "fded:bf35:8058:2137:fded:bf35:8058:2";
    peerIpv6 = "fded:bf35:8058:2137:fded:bf35:8058:1";
    peerHostname = "echoes";
  };

  services.rke2.extraFlags = [
    "--tls-san=animals"
    "--tls-san=dogs.home.parents-basement.win"
  ];
}
