# Razer Blade 15 Advanced (Mid 2021, RZ09-0409, USB 1532:0276): i7-11800H, RTX 3080 Laptop,
# 32GB, 1TB NVMe. KDE Plasma 6, Steam, WoW Forever (battlenet-umu), Jagex Launcher.
{ config, pkgs, lib, ... }:
let
  commonPackages = import ../../shared/packages.nix { inherit pkgs; };
in
{
  imports = [
    ./hardware-configuration.nix
    ../../shared/zsh.nix
    # Internal NVMe. The installer (install-host) WIPES it: verify the device with lsblk on the installer first.
    (import ../../shared/disko-single-disk.nix { device = "/dev/nvme0n1"; })
  ];

  # Same game paths as gaming-pc (Battle.net's S: drive = /games), here just a folder on the NVMe
  systemd.tmpfiles.rules = [ "d /games 0755 austin users -" ];

  networking.hostName = "razer-blade";
  networking.networkmanager.enable = true;
  hardware.bluetooth.enable = true;
  services.fwupd.enable = true;

  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;

  time.timeZone = "America/Denver";
  i18n.defaultLocale = "en_US.UTF-8";

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  nixpkgs.config.allowUnfree = true;

  zramSwap.enable = true;

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };
  # Optimus (no MUX): the panel is on the Intel iGPU, games render on the RTX 3080 through PRIME
  # offload, and the NVIDIA GPU powers off when idle (finegrained) so the desktop runs cool.
  # DXVK/VKD3D (WoW under Proton) pick the discrete GPU on their own; for native apps use
  # `nvidia-offload <cmd>` or Steam's `nvidia-offload %command%`.
  services.xserver.videoDrivers = [ "modesetting" "nvidia" ];
  hardware.nvidia = {
    open = true; # Ampere supports the open kernel modules
    modesetting.enable = true;
    nvidiaSettings = true;
    powerManagement = {
      enable = true;
      finegrained = true;
    };
    prime = {
      # Usual Blade 15 addresses; check with `lspci -d ::03xx` (00:02.0 -> PCI:0:2:0)
      intelBusId = "PCI:0:2:0";
      nvidiaBusId = "PCI:1:0:0";
    };
  };

  # Fans, power modes and keyboard lighting (razer-cli / Razer Settings), see ./cooling.nix
  services.razer-laptop-control.enable = true;
  blade.cooling.enable = true;

  services.desktopManager.plasma6.enable = true;
  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
  };

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };
  security.rtkit.enable = true;

  programs.firefox.enable = true;

  programs.steam = {
    enable = true;
    extraCompatPackages = [ pkgs.proton-ge-bin ];
  };
  programs.gamemode.enable = true;

  environment.systemPackages = commonPackages.cli ++ (with pkgs; [
    lutris
    winetricks
    mangohud
    lm_sensors
    nvtopPackages.full
    vim
    git
    htop
  ]);
  fonts.packages = commonPackages.fonts;

  # Prebuilt binaries (editor remote servers, Devin CLI, etc.)
  programs.nix-ld.enable = true;

  programs.ssh.knownHosts.github = {
    hostNames = [ "github.com" ];
    publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
  };

  # Build as the user (private heimdall input over the user's SSH key), activate with sudo
  programs.zsh.interactiveShellInit = lib.mkAfter ''
    alias rebuild="nixos-rebuild switch --flake ~/homelab/nix/hosts/razer-blade#razer-blade --sudo"
    alias wowf="wow-forever-umu" # launch WoW Forever (shared/games/wow-forever)
  '';

  programs.zsh.enable = true;
  users.users.austin = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "gamemode" "video" "systemd-journal" ];
    shell = pkgs.zsh;
    # Change with `passwd` on first login
    initialPassword = "changeme";
    openssh.authorizedKeys.keys = import ../../shared/ssh-keys.nix;
  };

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  system.stateVersion = "26.11";
}
