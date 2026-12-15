{
  imports = [
    ./modules/base.nix
    ./modules/dac.nix
    ./modules/rke2.nix
    ./modules/zfs.nix
  ];

  system.stateVersion = "26.11";
}
