{
  imports = [
    ./modules/base.nix
    ./modules/rke2.nix
  ];

  system.stateVersion = "26.11";
}
