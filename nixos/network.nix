{
  dogs-local = {
    _module.args.fluxCluster = "animals-local";
    imports = [
      ./configuration.nix
      ./hosts/dogs.nix
      ./vm.nix
      ./flux.nix
    ];
  };

  echoes-local = {
    _module.args.fluxCluster = "meddle-local";
    imports = [
      ./configuration.nix
      ./hosts/echoes.nix
      ./vm.nix
      ./flux.nix
    ];
  };
}
