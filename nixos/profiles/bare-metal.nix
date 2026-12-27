{ config, lib, ... }:
let
  device = config.homelab.osDisk;
  isOsDisk =
    path:
    builtins.match "/dev/disk/by-id/(ata|nvme)-[[:alnum:]][[:alnum:]_.:+-]*" path != null
    && builtins.match ".*-part[0-9]+" path == null;
in
{
  imports = [
    ../modules/clevis.nix
    ../modules/dac.nix
    ../modules/disko-root.nix
    ../modules/zfs.nix
  ];

  # Validate the value used by disko even when only a script is evaluated.
  options.homelab.osDisk = lib.mkOption {
    type = lib.types.addCheck lib.types.str isOsDisk;
    example = "/dev/disk/by-id/nvme-Samsung_SSD_980_PRO_1TB_S5GXNF0R123456";
    description = "Whole OS disk by ATA or NVMe ID, verified against the host's tank disks.";
  };

  config = {
    warnings = lib.optional (lib.hasInfix "REPLACE_WITH_" device) "Replace the placeholder OS disk '${device}' with the verified by-id path before installing.";

    disko.devices.disk.os.device = device;

    services.smartd = {
      enable = true;
      autodetect = true;
      defaults.autodetected = "-a -s (S/../.././02|L/../../6/03)";
    };
  };
}
