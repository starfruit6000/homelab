{
  imports = [ ../profiles/bare-metal.nix ];

  networking.hostName = "dogs";
  networking.hostId = "23bcd2d8";
  homelab.cluster = "animals";

  # Replace with the real OS boot disk /dev/disk/by-id/... path from the live ISO before running disko.
  # Never use /dev/sda or target any ZFS tank drive (/dev/disk/by-id/wwn-*).
  homelab.osDisk = "/dev/disk/by-id/ata-REPLACE_WITH_DOGS_OS_DISK_ID";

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
