{
  imports = [
    ../profiles/bare-metal.nix
    ../modules/intel-gpu.nix
  ];

  networking.hostName = "echoes";
  networking.hostId = "6bba5d7b";
  homelab.cluster = "meddle";

  # Replace with the real NVMe OS boot disk /dev/disk/by-id/... path from the live ISO before running disko.
  # Never target any ZFS tank drive (/dev/disk/by-id/wwn-*).
  homelab.osDisk = "/dev/disk/by-id/nvme-REPLACE_WITH_ECHOES_OS_DISK_ID";

  homelab.dac = {
    enable = true;
    nic = "enp3s0f1np1";
    ipv6 = "fded:bf35:8058:2137:fded:bf35:8058:1";
    peerIpv6 = "fded:bf35:8058:2137:fded:bf35:8058:2";
    peerHostname = "dogs";
  };

  services.rke2.extraFlags = [
    "--tls-san=meddle"
    "--tls-san=echoes.home.parents-basement.win"
  ];
}
