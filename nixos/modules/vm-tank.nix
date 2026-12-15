{ cluster }:
{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  vm = config.virtualisation.vmVariant;
  name = "run-${config.system.name}-vm";
  serial = "tank-${config.networking.hostName}";
  disk = "/dev/disk/by-id/virtio-${serial}";
  runner = pkgs.writeShellScript name ''
    set -eu
    umask 077
    export PATH="${pkgs.coreutils}/bin:$PATH"
    root=$(readlink -f "''${NIX_DISK_IMAGE:-${vm.virtualisation.diskImage}}")
    export NIX_TANK_IMAGE="''${root%.qcow2}.tank.qcow2"
    if [[ ! -e "$NIX_TANK_IMAGE" ]]; then
      # Publish the finished image without replacing an existing disk.
      tmp=$(mktemp "$NIX_TANK_IMAGE.XXXXXX")
      trap 'rm -f "$tmp"' EXIT
      ${vm.virtualisation.qemu.package}/bin/qemu-img create -f qcow2 "$tmp" 64G
      ln -T "$tmp" "$NIX_TANK_IMAGE"
      rm "$tmp"
      trap - EXIT
    elif [[ ! -f "$root" ]]; then
      echo "Missing VM root disk containing the tank key: $root" >&2
      exit 1
    fi
    exec ${vm.system.build.vm}/bin/${name} "$@"
  '';
in
{
  # Wrap only the outer runner. The QEMU variant supplies the actual VM.
  system.build.vm = lib.mkIf (!(options ? virtualisation.qemu.package)) (
    pkgs.runCommand "nixos-vm" { meta.mainProgram = name; } ''
      mkdir -p "$out/bin"
      ln -s ${runner} "$out/bin/${name}"
      ln -s ${vm.system.build.vm}/system "$out/system"
    ''
  );

  virtualisation.vmVariant =
    { config, utils, ... }:
    let
      device = "${utils.escapeSystemdPath disk}.device";
    in
    {
      imports = [ ./zfs.nix ];

      virtualisation.qemu.drives = lib.mkAfter [
        {
          name = "tank";
          file = ''"$NIX_TANK_IMAGE"'';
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
    };
}
