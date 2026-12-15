{ cluster }:
{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
let
  serial = "tank-${config.networking.hostName}";
  disk = "/dev/disk/by-id/virtio-${serial}";
  device = "${utils.escapeSystemdPath disk}.device";
in
{
  imports = [ ./zfs.nix ];

  virtualisation.qemu.drives = lib.mkAfter [
    {
      name = "tank";
      file = ''"''${NIX_TANK_IMAGE:-''${NIX_DISK_IMAGE%.qcow2}.tank.qcow2}"'';
      driveExtraOpts.format = "qcow2";
      deviceExtraOpts.serial = serial;
    }
  ];

  # Whole-disk ZFS stores the pool on its first GPT partition.
  boot.zfs.pools.tank.devNodes = "${disk}-part1";

  # Existing disks are imported by NixOS. Never format on import failure.
  systemd.services.zfs-import-tank = {
    requires = [ device ];
    after = [ device ];
    path = [
      config.boot.zfs.package
      pkgs.util-linux
    ];
    preStart = ''
      key=/root/tank_keyfile
      if [[ -e "$key" ]]; then
        exit 0
      fi
      disk=${disk}
      if blkid -p "$disk" || [[ $? != 2 ]]; then
        echo "Refusing to initialize $disk without its original key" >&2
        exit 1
      fi

      umask 077
      head -c 32 /dev/urandom > "$key"
      zpool create -o ashift=12 -O compression=lz4 \
        -O encryption=aes-256-gcm -O keyformat=raw -O keylocation="file://$key" \
        tank "$disk"
    '';
  };

  systemd.services.zfs-mount.postStart = ''
    ${config.boot.zfs.package}/bin/zfs create -p tank/active/openebs
    ${config.boot.zfs.package}/bin/zfs create -p tank/non-failover/${cluster}/openebs
  '';
}
