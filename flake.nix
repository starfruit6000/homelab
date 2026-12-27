{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, disko, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      mkHost =
        hostModule:
        nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            disko.nixosModules.disko
            ./nixos/configuration.nix
            hostModule
          ];
        };
    in
    {
      formatter.${system} = pkgs.nixfmt-tree;

      checks.${system} = {
        zfs-pool-setup = pkgs.testers.runNixOSTest {
          imports = [ ./nixos/tests/zfs-pool-setup.nix ];
          defaults.imports = [ disko.nixosModules.disko ];
        };
        disko-clevis = pkgs.testers.runNixOSTest (
          import ./nixos/tests/disko-clevis.nix { inherit disko nixpkgs; }
        );
      };

      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          age
          ansible
          fluxcd
          jq
          kubectl
          kubernetes-helm
          kustomize
          nixfmt
          opentofu
          renovate
          sops
          velero
        ];
      };

      nixosConfigurations = {
        dogs = mkHost ./nixos/hosts/dogs.nix;
        echoes = mkHost ./nixos/hosts/echoes.nix;
        dogs-local = mkHost ./nixos/hosts/dogs-local.nix;
        echoes-local = mkHost ./nixos/hosts/echoes-local.nix;
      };
    };
}
