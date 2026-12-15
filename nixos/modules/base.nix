{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homelab.base;
in
{
  options.homelab.base = {
    adminUser = lib.mkOption {
      type = lib.types.str;
      default = "gorgonzola5000";
      description = "Primary administrative user with wheel/sudo and SSH key access.";
    };

    authorizedKeys = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEYvFzxKITQThdEDskh56pVQYTenqu6mAQnW0XCjTb5G maciej@michalek.sh-2026-09-21"
      ];
      description = "Non-secret SSH public keys authorized for root and the administrative user.";
    };
  };

  config = {
    time.timeZone = lib.mkDefault "Europe/Warsaw";
    i18n.defaultLocale = lib.mkDefault "en_US.UTF-8";

    services.journald.settings.Journal.Storage = "persistent";

    services.openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "prohibit-password";
      };
    };

    users.users = {
      root.openssh.authorizedKeys.keys = cfg.authorizedKeys;
      ${cfg.adminUser} = {
        isNormalUser = true;
        extraGroups = [ "wheel" ];
        openssh.authorizedKeys.keys = cfg.authorizedKeys;
      };
    };

    security.sudo.wheelNeedsPassword = false;

    nix = {
      settings = {
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        auto-optimise-store = true;
      };
      gc = {
        automatic = true;
        dates = "weekly";
        options = "--delete-older-than 30d";
      };
    };

    environment.systemPackages = with pkgs; [
      curl
      git
      htop
      jq
      less
      neovim
      vim
    ];
  };
}
