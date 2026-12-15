{ config, lib, ... }:
{
  imports = [ ./zfs.nix ];

  virtualisation.qemu.drives = lib.mkAfter [
    {
      name = "tank";
      file = ''"''${NIX_TANK_IMAGE:-''${NIX_DISK_IMAGE%.qcow2}.tank.qcow2}"'';
      driveExtraOpts.format = "qcow2";
      deviceExtraOpts.serial = "tank-${config.networking.hostName}";
    }
  ];
}
