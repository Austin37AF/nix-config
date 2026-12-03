# Razer Blade Home Manager settings
{ lib, pkgs, ... }:
{
  imports = [ ../../shared/devin ];

  home.packages = with pkgs; [
    devin-desktop
    devin-cli
    discord
    google-chrome
  ];

  # Battle.net + WoW Forever launchers and declarative addons (shared/games/wow-forever)
  programs.wow-forever = {
    enable = true;
    prefix = "/games/battlenet-umu/prefix"; # same layout as gaming-pc (a plain folder here)
    # install WoW to Battle.net's S: drive (/games), outside the prefix
    installDir = "/games/World of Warcraft/_forever_";
    # Pinned CurseForge files (Forever Guide, Details! damage meter). Bump them with
    # `wow-addons-update`, then commit and rebuild; add one by its CurseForge Project ID there.
    curseforgeAddons = lib.importJSON ../../shared/games/wow-forever/curseforge.json;
  };

  # Official Jagex Launcher (OSRS/RuneLite) via umu + Proton-GE (shared/games/jagex-launcher)
  programs.jagex-launcher = {
    enable = true;
    prefix = "/games/jagex-umu/prefix"; # same layout as gaming-pc (a plain folder here)
  };

  # GitHub key for this machine (~/.ssh/razer-blade); ad-hoc hosts go in ~/.ssh/config.local
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    includes = [ "config.local" ];
    settings."github.com" = {
      IdentityFile = "~/.ssh/razer-blade";
      IdentitiesOnly = "yes";
      AddKeysToAgent = "yes";
    };
  };

  # direnv loads the dev shell for repos under ~/repos, as on WSL (see hosts/wsl/home.nix)
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    enableZshIntegration = false; # shared/zsh.nix already runs `direnv hook zsh`
  };

  home.file = {
    ".config/direnv/direnv.toml".text = ''
      [global]
      hide_env_diff = true

      [whitelist]
      exact = ["/home/austin/repos/.envrc", "/home/austin/homelab/nix/.envrc"]
    '';

    "repos/.envrc".text = ''
      use flake /home/austin/homelab/nix
      watch_file /home/austin/homelab/nix/flake.lock /home/austin/homelab/nix/shared/devshell.nix /home/austin/homelab/nix/shared/packages.nix /home/austin/homelab/nix/shared/env.nix
    '';
  };
}
