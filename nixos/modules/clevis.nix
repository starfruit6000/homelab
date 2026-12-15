{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homelab.clevis;
in
{
  options.homelab.clevis = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Enable unattended LUKS root unlock in initrd using Clevis/Tang via
        `boot.initrd.clevisLuksAskpass`.

        This reads Clevis JWE tokens stored directly in the LUKS2 header (bound
        post-install via `clevis luks bind`), so no JWE files or secrets need to
        be committed to Git or placed in `/nix/store`. If Tang is unreachable at
        boot, systemd falls back seamlessly to the interactive emergency
        passphrase prompt.
      '';
    };

    tangUrl = lib.mkOption {
      type = lib.types.str;
      default = "http://10.5.137.3:7500";
      description = ''
        Tang server URL to bind against during host installation:
        `clevis luks bind -d /dev/disk/by-partlabel/disk-os-luks tang '{"url":"<tangUrl>"}'`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # NixOS 26.11 uses systemd stage-1 unconditionally (boot.initrd.systemd.enable
    # was removed). `clevisLuksAskpass` unlocks LUKS2 devices using tokens bound
    # in the LUKS header while running in parallel with interactive passphrase
    # fallback.
    boot.initrd = {
      clevisLuksAskpass = {
        enable = true;
        useTang = true;
      };

      network = {
        enable = true;
        flushBeforeStage2 = true;
      };

      # Hosts have multiple NICs (including an unrouted DAC link); consider the
      # initrd network online as soon as the management interface comes up.
      systemd.network.wait-online.anyInterface = lib.mkDefault true;
    };

    environment.systemPackages = [
      pkgs.clevis
    ];
  };
}
