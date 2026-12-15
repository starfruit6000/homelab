{
  networking.hostName = "dogs";

  # Replace with the real OS boot disk /dev/disk/by-id/... path from the live ISO before running disko.
  # Never use /dev/sda or target any ZFS tank drive (/dev/disk/by-id/wwn-*).
  homelab.osDisk = "/dev/disk/by-id/ata-REPLACE_WITH_DOGS_OS_DISK_ID";

  services.rke2.extraFlags = [
    "--tls-san=animals"
    "--tls-san=dogs.home.parents-basement.win"
  ];
}
