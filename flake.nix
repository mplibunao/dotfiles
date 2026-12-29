{
  description = "MP's nix-darwin + Home Manager configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    darwin = {
      url = "github:nix-darwin/nix-darwin"; # master has system.primaryUser
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager"; # master for nixpkgs-unstable
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hunk = {
      url = "github:modem-dev/hunk/v0.26.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    opencode.url = "github:anomalyco/opencode/v2.6.7";
  };

  outputs =
    {
      darwin,
      home-manager,
      hunk,
      nixpkgs,
      opencode,
      ...
    }:
    {
      # The Mac builds the aarch64-darwin archive. The Linux output is the
      # same expression for the linux_amd64 archive, so the package can be
      # built and run off the Mac. cli-proxy-api-aarch64-darwin unpacks the
      # Mac archive with a Linux stdenv when no Darwin builder is available.
      packages = nixpkgs.lib.genAttrs [ "aarch64-darwin" "x86_64-linux" ] (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
        in
        {
          cli-proxy-api = pkgs.callPackage ./packages/cli-proxy-api { };
        }
        // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
          cli-proxy-api-aarch64-darwin = pkgs.callPackage ./packages/cli-proxy-api {
            targetSystem = "aarch64-darwin";
          };
        }
      );

      darwinConfigurations."m5-mbp" = darwin.lib.darwinSystem {
        system = "aarch64-darwin";
        modules = [
          ./hosts/m5-mbp/configuration.nix
          home-manager.darwinModules.home-manager
          {
            home-manager.extraSpecialArgs = { inherit hunk opencode; };
          }
        ];
      };
    };
}
