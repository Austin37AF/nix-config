{
  description = "razer-blade: Razer Blade 15 Advanced (Mid 2021) laptop (KDE Plasma 6, Steam, WoW Forever)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # Declarative disk partitioning (used by the installer)
    disko.url = "github:nix-community/disko/latest";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    # Tiger Lake CPU/iGPU, NVIDIA PRIME offload, laptop defaults
    nixos-hardware.url = "github:NixOS/nixos-hardware";

    # Fan RPM, power modes and keyboard lighting over Razer's USB protocol (what Synapse does on Windows)
    razer-laptop-control.url = "github:JosuGZ/razer-laptop-control";
    razer-laptop-control.inputs.nixpkgs.follows = "nixpkgs";

    # Homelab CLI
    heimdall.url = "git+ssh://git@github.com/Austin37AF/heimdall";
    heimdall.inputs.nixpkgs.follows = "nixpkgs";

    # Battle.net via umu-launcher, wrapped by ../../shared/games/wow-forever
    battlenet-umu.url = "github:jacobjdowning/battlenet-umu";
    battlenet-umu.inputs.nixpkgs.follows = "nixpkgs";
  };

  # Install: boot the installer ISO and run `install-host razer-blade`
  # Rebuild on the laptop: `rebuild` (builds as the user, activates with sudo)
  outputs = { self, nixpkgs, home-manager, disko, nixos-hardware, razer-laptop-control, heimdall, battlenet-umu, ... }: {
    nixosConfigurations."razer-blade" = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        ./default.nix
        ./cooling.nix
        disko.nixosModules.disko
        nixos-hardware.nixosModules.common-pc-laptop
        nixos-hardware.nixosModules.common-pc-laptop-ssd
        "${nixos-hardware}/common/cpu/intel/tiger-lake"
        nixos-hardware.nixosModules.common-gpu-nvidia # PRIME offload
        "${nixos-hardware}/common/gpu/nvidia/ampere"
        razer-laptop-control.nixosModules.default
        { system.configurationRevision = self.rev or self.dirtyRev or null; }
        { environment.systemPackages = [ heimdall.packages.x86_64-linux.default ]; }
        home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          home-manager.backupFileExtension = "hm-backup";
          home-manager.users.austin = {
            imports = [
              ../../shared/home.nix
              ./home.nix
              battlenet-umu.homeModules.default
              ../../shared/games/wow-forever
              ../../shared/games/jagex-launcher
            ];
          };
        }
      ];
    };
  };
}
