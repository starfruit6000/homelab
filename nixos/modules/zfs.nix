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
  boot.zfs.requestEncryptionCredentials = true;

  # NixOS loads keys during import. Check encryption before mounting.
  systemd.services.zfs-mount = {
    requires = [ "zfs-import-tank.service" ];
    after = [ "zfs-import-tank.service" ];
    path = [ config.boot.zfs.package ];
    preStart = ''
      datasets=$(zfs list -Hr -t filesystem,volume -o name,encryption,keystatus tank)
      while IFS=$'\t' read -r dataset encryption status; do
        if [[ "$encryption" == off || "$status" != available ]]; then
          echo "Refusing to mount $dataset (encryption=$encryption, keystatus=$status)" >&2
          exit 1
        fi
      done <<< "$datasets"
    '';
  };

  systemd.services.rke2-server = {
    requires = [ "zfs-mount.service" ];
    after = [ "zfs-mount.service" ];
  };

  services.zfs.autoScrub = {
    enable = true;
    interval = "monthly";
    pools = [ "tank" ];
  };
}
