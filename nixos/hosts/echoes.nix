{
  networking.hostName = "echoes";

  # Replace with the real NVMe OS boot disk /dev/disk/by-id/... path from the live ISO before running disko.
  # Never target any ZFS tank drive (/dev/disk/by-id/wwn-*).
  homelab.osDisk = "/dev/disk/by-id/nvme-REPLACE_WITH_ECHOES_OS_DISK_ID";

  services.rke2.extraFlags = [
    "--tls-san=meddle"
    "--tls-san=echoes.home.parents-basement.win"
  ];
}
