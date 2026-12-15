{ config, lib, ... }:
let
  cfg = config.homelab;
in
{
  options.homelab.osDisk = lib.mkOption {
    type = lib.types.str;
    example = "/dev/disk/by-id/nvme-Samsung_SSD_980_PRO_1TB_S5GXNF0R123456";
    description = ''
      Path to the single dedicated OS boot disk managed by disko.
      Bare-metal hosts must use a stable `/dev/disk/by-id/...` path (never `/dev/sd*`
      and never any ZFS `tank` WWN drive under `/dev/disk/by-id/wwn-*`).
      Local VM hosts may use `/dev/vda`.
    '';
  };

  config = {
    assertions = [
      {
        assertion = !lib.hasPrefix "/dev/disk/by-id/wwn-" cfg.osDisk;
        message = "homelab.osDisk (${cfg.osDisk}) must never target a ZFS tank WWN drive (/dev/disk/by-id/wwn-*).";
      }
      {
        assertion = !lib.hasPrefix "/dev/sd" cfg.osDisk;
        message = "homelab.osDisk (${cfg.osDisk}) must not use unstable /dev/sd* paths; use /dev/disk/by-id/... instead.";
      }
      {
        assertion = lib.hasPrefix "/dev/disk/by-id/" cfg.osDisk || lib.hasPrefix "/dev/vd" cfg.osDisk;
        message = "homelab.osDisk (${cfg.osDisk}) must be a /dev/disk/by-id/... path (or /dev/vd* for local VMs).";
      }
    ];

    warnings = lib.optional (lib.hasInfix "REPLACE_WITH_" cfg.osDisk) (
      "homelab.osDisk is set to placeholder '${cfg.osDisk}'; replace it with the real /dev/disk/by-id/... "
      + "path from the live ISO before running disko on bare metal."
    );

    boot.loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = lib.mkDefault 10;
      };
      efi.canTouchEfiVariables = lib.mkDefault true;
    };

    disko.devices = {
      disk = {
        os = {
          type = "disk";
          device = cfg.osDisk;
          content = {
            type = "gpt";
            partitions = {
              ESP = {
                size = "1G";
                type = "EF00";
                content = {
                  type = "filesystem";
                  format = "vfat";
                  mountpoint = "/boot";
                  mountOptions = [ "umask=0077" ];
                };
              };
              luks = {
                size = "100%";
                content = {
                  type = "luks";
                  name = "root";
                  extraFormatArgs = [
                    "--type"
                    "luks2"
                  ];
                  settings = {
                    allowDiscards = true;
                  };
                  content = {
                    type = "filesystem";
                    format = "ext4";
                    mountpoint = "/";
                  };
                };
              };
            };
          };
        };
      };
    };
  };
}
