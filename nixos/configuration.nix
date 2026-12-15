{
  imports = [
    ./modules/base.nix
    ./modules/dac.nix
    ./modules/intel-gpu.nix
    ./modules/rke2.nix
    ./modules/zfs.nix
  ];

  system.stateVersion = "26.11";

  homelab.rke2.enable = true;
  homelab.zfs.enable = true;
}
