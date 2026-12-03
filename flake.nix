{
  description = "NixOS configuration with Hyprland and Home Manager";

  nixConfig = {
    extra-substituters = [ "https://noctalia.cachix.org" ];
    extra-trusted-public-keys = [ "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4=" ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager.url = "github:nix-community/home-manager/master";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # Secrets (API keys) encrypted with age — see ./secrets/secrets.nix
    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";

    # Luciole (Noctalia Files) — omitindo follows para aproveitar o binary cache da Cachix
    luciole.url = "github:noctalia-dev/luciole/cachix";
  };

  outputs = { nixpkgs, home-manager, ... }@inputs:
    let
      system = "x86_64-linux";
      mkHost = hostName: nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit inputs hostName; };
        modules = [ ./hosts/${hostName} ];
      };
    in {
      devShells.${system}.default = import ./shell.nix {
        pkgs = import nixpkgs {
          inherit system;
          overlays = [ (import ./overlays/ai-tools.nix) ];
        };
      };

      nixosConfigurations = {
        "nixos-btw" = mkHost "nixos-btw";
        "arrow" = mkHost "arrow";
      };
    };
}
