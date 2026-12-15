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
  # Use the runtime key file even for replicated encryption roots set to prompt.
  boot.zfs.requestEncryptionCredentials = false;

  # The packaged zfs-load-key.service is masked. Unlock before zfs mount -a.
  systemd.services.zfs-mount = {
    requires = [ "zfs-import-tank.service" ];
    after = [ "zfs-import-tank.service" ];
    path = [ config.boot.zfs.package ];
    preStart = ''
      keyfile=/root/tank_keyfile
      if [[ ! -s "$keyfile" ]]; then
        echo "Missing or empty ZFS key file: $keyfile" >&2
        exit 1
      fi

      datasets=$(zfs list -Hr -t filesystem,volume -o name,encryptionroot,keystatus tank)
      while IFS=$'\t' read -r dataset root status; do
        if [[ -z "$root" || "$root" == "-" ]]; then
          echo "Refusing to mount unencrypted dataset: $dataset" >&2
          exit 1
        fi

        # Inherited keys are loaded once at the encryption root.
        [[ "$dataset" == "$root" ]] || continue
        if [[ "$status" == available ]]; then
          zfs load-key -n -L "file://$keyfile" "$dataset"
        else
          zfs load-key -L "file://$keyfile" "$dataset"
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
