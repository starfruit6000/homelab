{
  imports = [
    ./modules/base.nix
    ./modules/disko-root.nix
    ./modules/clevis.nix
    ./modules/rke2.nix
  ];

  system.stateVersion = "26.11";
}
