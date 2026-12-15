{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homelab.intelGpu;
in
{
  options.homelab.intelGpu = {
    enable = lib.mkEnableOption "Intel VA-API/QSV hardware transcoding support";
  };

  config = lib.mkIf cfg.enable {
    hardware.enableRedistributableFirmware = lib.mkDefault true;

    hardware.graphics = {
      enable = true;
      extraPackages = with pkgs; [
        intel-media-driver
        vpl-gpu-rt
      ];
    };

    environment.systemPackages = with pkgs; [
      intel-gpu-tools
    ];
  };
}
