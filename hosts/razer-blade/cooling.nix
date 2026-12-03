# Keeps the Blade cooler while a game runs. A user service (blade-cool-auto) watches for games
# (WoW, RuneLite, or anything started with `gamemoderun`) and runs `blade-cool on`, then
# `blade-cool off` once they exit:
#   on:  razer-cli sets the embedded controller's power mode and a fixed fan RPM (plugged in),
#        and blade-cool.service (root) caps the CPU's max frequency and locks the GPU's clocks.
#   off: Balanced with automatic fans, caps removed.
# Manual control: `blade-cool on|off|status`; `systemctl --user stop blade-cool-auto` pauses
# the watcher until the next login.
{ config, lib, pkgs, ... }:
let
  cfg = config.blade.cooling;
  razerCli = "${config.services.razer-laptop-control.package}/bin/razer-cli";
  nvidiaSmi = "${config.hardware.nvidia.package.bin}/bin/nvidia-smi";
  maxPerfPct = "/sys/devices/system/cpu/intel_pstate/max_perf_pct";

  capsOn = pkgs.writeShellScript "blade-cool-caps-on" ''
    echo ${toString cfg.cpuMaxPerfPct} > ${maxPerfPct}
    ${lib.optionalString (cfg.gpuMaxClockMHz != null) ''
      ${nvidiaSmi} --lock-gpu-clocks=0,${toString cfg.gpuMaxClockMHz} || echo "nvidia-smi: GPU clock lock failed"
    ''}
  '';
  capsOff = pkgs.writeShellScript "blade-cool-caps-off" ''
    echo 100 > ${maxPerfPct}
    ${lib.optionalString (cfg.gpuMaxClockMHz != null) ''
      ${nvidiaSmi} --reset-gpu-clocks || echo "nvidia-smi: GPU clock reset failed"
    ''}
  '';

  blade-cool = pkgs.writeShellApplication {
    name = "blade-cool";
    runtimeInputs = [ pkgs.systemd pkgs.coreutils ];
    text = ''
      razer() { ${razerCli} "$@" || echo "razer-cli $* failed (is razerdaemon running?)" >&2; }
      # Set while the profile is on, so a login after a crash knows to undo it
      marker="''${XDG_STATE_HOME:-$HOME/.local/state}/blade-cool-on"
      case "''${1:-status}" in
        on)
          razer write power ac ${toString cfg.powerMode}
          razer write fan ac ${toString cfg.fanRpm}
          systemctl start blade-cool.service
          mkdir -p "$(dirname "$marker")" && touch "$marker"
          ;;
        off)
          razer write power ac 0
          razer write fan ac 0
          systemctl stop blade-cool.service
          rm -f "$marker"
          ;;
        status)
          if [ -e "$marker" ]; then echo "profile: on"; else echo "profile: off"; fi
          echo "caps (blade-cool.service): $(systemctl is-active blade-cool.service || true)"
          echo "cpu max_perf_pct: $(cat ${maxPerfPct})"
          razer read power ac
          razer read fan ac
          ;;
        *)
          echo "usage: blade-cool on|off|status" >&2
          exit 2
          ;;
      esac
    '';
  };

  watcher = pkgs.writeShellApplication {
    name = "blade-cool-auto";
    runtimeInputs = [ blade-cool pkgs.procps pkgs.gamemode pkgs.gnugrep pkgs.coreutils ];
    text = ''
      games=${lib.escapeShellArg (lib.concatMapStringsSep "|" lib.escapeRegex cfg.games)}
      active=0
      trap '[ "$active" = 1 ] && blade-cool off; exit 0' TERM INT
      # Undo a profile left on by a crash; otherwise keep the user's own Razer settings
      if [ -e "''${XDG_STATE_HOME:-$HOME/.local/state}/blade-cool-on" ]; then blade-cool off >/dev/null; fi
      while true; do
        if pgrep -x "$games" >/dev/null || gamemoded --status 2>/dev/null | grep -q 'is active'; then
          if [ "$active" = 0 ]; then echo "game running: blade-cool on"; blade-cool on || true; active=1; fi
        elif [ "$active" = 1 ]; then
          echo "no game running: blade-cool off"; blade-cool off || true; active=0
        fi
        sleep 10 & wait $!
      done
    '';
  };
in
{
  options.blade.cooling = {
    enable = lib.mkEnableOption "the automatic cooler-gaming profile (blade-cool)";
    powerMode = lib.mkOption {
      description = "Razer power mode while gaming on AC: 0 Balanced, 1 Gaming, 2 Creator, 3 Silent (4 Custom ignores fixed fan RPM, so it isn't offered)";
      type = lib.types.ints.between 0 3;
      default = 0;
    };
    fanRpm = lib.mkOption {
      description = "Fixed fan RPM while gaming on AC (0 = automatic; this model allows 3500-5000)";
      type = lib.types.ints.between 0 5000;
      default = 5000;
    };
    cpuMaxPerfPct = lib.mkOption {
      description = "CPU frequency cap while gaming, in percent of max turbo (intel_pstate max_perf_pct; 11th-gen Intel can't be undervolted)";
      type = lib.types.ints.between 20 100;
      default = 80;
    };
    gpuMaxClockMHz = lib.mkOption {
      description = "NVIDIA GPU clock cap while gaming (nvidia-smi --lock-gpu-clocks), null = no cap";
      type = lib.types.nullOr lib.types.ints.positive;
      default = 1500;
    };
    games = lib.mkOption {
      description = "Process names (exact) that switch the profile on";
      type = lib.types.listOf lib.types.str;
      default = [ "Wow.exe" "WowClassic.exe" "RuneLite.exe" ];
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ blade-cool ];

    systemd.services.blade-cool = {
      description = "Cap CPU and GPU clocks while gaming (blade-cool)";
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = capsOn;
        ExecStop = capsOff;
      };
    };

    # Lets logged-in users start/stop just that unit without sudo
    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (action.id == "org.freedesktop.systemd1.manage-units" &&
            action.lookup("unit") == "blade-cool.service" &&
            (action.lookup("verb") == "start" || action.lookup("verb") == "stop") &&
            subject.isInGroup("users")) {
          return polkit.Result.YES;
        }
      });
    '';

    systemd.user.services.blade-cool-auto = {
      description = "Switch to the cooler gaming profile while a game runs";
      unitConfig.ConditionUser = "!@system";
      after = [ "razerdaemon.service" "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      wantedBy = [ "graphical-session.target" ];
      serviceConfig = {
        ExecStart = lib.getExe watcher;
        Restart = "on-failure";
      };
    };
  };
}
