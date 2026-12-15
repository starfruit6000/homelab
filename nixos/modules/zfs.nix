{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homelab.zfs;
in
{
  options.homelab.zfs = {
    enable = lib.mkEnableOption "ZFS storage, scrubbing, keyfile unlock, and SMART monitoring";

    pool = lib.mkOption {
      type = lib.types.str;
      default = "tank";
      description = "Name of the ZFS data pool managed on this host.";
    };

    importPool = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to import the configured ZFS pool automatically at boot via boot.zfs.extraPools.";
    };

    keyfilePath = lib.mkOption {
      type = lib.types.str;
      default = "/root/${cfg.pool}_keyfile";
      description = "Path to the host-local ZFS encryption keyfile loaded before zfs-mount.service.";
    };
  };

  config = lib.mkIf cfg.enable {
    boot.supportedFilesystems = [ "zfs" ];
    # In nixos-26.11, pkgs.linuxPackages tracks the OpenZFS-compatible LTS kernel (6.18.x);
    # boot.zfs.package.latestCompatibleLinuxPackages is deprecated and aliases pkgs.linuxPackages.
    boot.kernelPackages = lib.mkDefault pkgs.linuxPackages;
    boot.zfs.extraPools = lib.optionals cfg.importPool [ cfg.pool ];
    # Encryption key loading is handled gracefully by zfs-load-key.service so boot
    # never hangs or fails if the tier-0 keyfile has not been placed yet.
    boot.zfs.requestEncryptionCredentials = lib.mkDefault false;

    systemd.services.zfs-load-key = {
      description = "Load ZFS encryption keys";
      after = [ "zfs-import.target" ];
      before = [ "zfs-mount.service" ];
      wantedBy = [ "zfs-mount.service" ];
      unitConfig = {
        DefaultDependencies = false;
        ConditionPathExists = cfg.keyfilePath;
      };
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      path = [ config.boot.zfs.package ];
      script = ''
        if zpool list -H "${cfg.pool}" >/dev/null 2>&1; then
          zfs load-key -a
        fi
      '';
    };

    services.zfs.autoScrub = {
      enable = true;
      interval = "monthly";
      pools = [ cfg.pool ];
    };

    services.smartd = {
      enable = true;
      autodetect = true;
      defaults.autodetected = "-a -s (S/../.././02|L/../../6/03)";
    };
  };
}
