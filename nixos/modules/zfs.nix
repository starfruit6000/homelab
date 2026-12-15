{
  config,
  lib,
  pkgs,
  ...
}:
{
  boot.supportedFilesystems = [ "zfs" ];
  # In nixos-26.11, pkgs.linuxPackages tracks the OpenZFS-compatible LTS kernel (6.18.x).
  boot.kernelPackages = lib.mkDefault pkgs.linuxPackages;
  boot.zfs.extraPools = [ "tank" ];
  # Key loading is handled gracefully by zfs-load-key.service so boot never blocks
  # if /root/tank_keyfile or the pool is not present yet.
  boot.zfs.requestEncryptionCredentials = lib.mkDefault false;

  systemd.services.zfs-load-key = {
    description = "Load ZFS encryption keys";
    after = [ "zfs-import.target" ];
    before = [ "zfs-mount.service" ];
    wantedBy = [ "zfs-mount.service" ];
    unitConfig = {
      DefaultDependencies = false;
      ConditionPathExists = "/root/tank_keyfile";
    };
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    path = [ config.boot.zfs.package ];
    script = ''
      if zpool list -H tank >/dev/null 2>&1; then
        zfs load-key -a
      fi
    '';
  };

  services.zfs.autoScrub = {
    enable = true;
    interval = "monthly";
    pools = [ "tank" ];
  };

  services.smartd = {
    enable = true;
    autodetect = true;
    defaults.autodetected = "-a -s (S/../.././02|L/../../6/03)";
  };
}
