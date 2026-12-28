{ config, lib, pkgs, ... }:

let
  cfg = config.my.roles.gaming;
  longshotLauncher = pkgs.callPackage ../../pkgs/longshot-launcher.nix { };

  cs2MouseDpi = pkgs.writeShellApplication {
    name = "cs2-mouse-dpi";
    runtimeInputs = with pkgs; [
      libratbag
      procps
      gawk
      coreutils
    ];
    text = ''
      MOUSE_PATTERN=${lib.escapeShellArg cfg.cs2DpiSync.devicePattern}
      CS2_PROFILE=${lib.escapeShellArg (toString cfg.cs2DpiSync.cs2Profile)}
      DESKTOP_PROFILE=${lib.escapeShellArg (toString cfg.cs2DpiSync.desktopProfile)}
      POLL_INTERVAL=${lib.escapeShellArg (toString cfg.cs2DpiSync.pollInterval)}

      find_mouse() {
        local list_output
        if ! list_output="$(ratbagctl list 2>/dev/null)"; then
          return 1
        fi

        awk -F':' -v pat="$MOUSE_PATTERN" '
          BEGIN { IGNORECASE = 1 }
          $0 ~ pat {
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", $1)
            print $1
            exit
          }
        ' <<< "$list_output"
      }

      set_profile() {
        local target="$1"
        local dev
        dev="$(find_mouse || true)"
        if [ -z "$dev" ]; then
          return 1
        fi

        local current
        current="$(ratbagctl "$dev" profile active get 2>/dev/null || true)"
        if [ "$current" = "$target" ]; then
          return 0
        fi

        if ratbagctl "$dev" profile active set "$target" >/dev/null 2>&1; then
          echo "cs2-mouse-dpi: perfil ativo alterado para $target ($dev)"
          return 0
        fi

        return 1
      }

      applied_state=""
      last_error_state=""

      # Se o CS2 não estiver aberto ao iniciar o serviço, preserva o perfil atual do desktop
      if ! pgrep -x cs2 >/dev/null 2>&1; then
        applied_state="desktop"
      fi

      cleanup() {
        trap - EXIT INT TERM
        if [ "$applied_state" = "cs2" ]; then
          set_profile "$DESKTOP_PROFILE" || true
        fi
      }
      trap cleanup EXIT
      trap 'exit 0' INT TERM

      while true; do
        if pgrep -x cs2 >/dev/null 2>&1; then
          desired_state="cs2"
          target_profile="$CS2_PROFILE"
        else
          desired_state="desktop"
          target_profile="$DESKTOP_PROFILE"
        fi

        if [ "$desired_state" != "$applied_state" ]; then
          if set_profile "$target_profile"; then
            applied_state="$desired_state"
            last_error_state=""
          elif [ "$last_error_state" != "$desired_state" ]; then
            echo "cs2-mouse-dpi: mouse não disponível ainda; aguardando para aplicar perfil $target_profile ($desired_state)" >&2
            last_error_state="$desired_state"
          fi
        fi

        sleep "$POLL_INTERVAL"
      done
    '';
  };
in
{
  options.my.roles.gaming = {
    enable = lib.mkEnableOption "Gaming Role (Steam, GameMode, graphics, kernel tuning and desktop profile)";

    cs2DpiSync = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Alterna automaticamente o perfil de DPI do mouse via ratbagctl quando o CS2 abre e fecha.";
      };

      devicePattern = lib.mkOption {
        type = lib.types.str;
        default = "PRO X";
        description = "Padrão (case-insensitive) para identificar o mouse na saída de `ratbagctl list`.";
      };

      cs2Profile = lib.mkOption {
        type = lib.types.int;
        default = 0;
        description = "Índice do perfil do mouse (ratbagctl) usado enquanto o CS2 está aberto (Profile 0 = 800 DPI).";
      };

      desktopProfile = lib.mkOption {
        type = lib.types.int;
        default = 1;
        description = "Índice do perfil do mouse (ratbagctl) restaurado quando o CS2 fecha (Profile 1 = 3000 DPI).";
      };

      pollInterval = lib.mkOption {
        type = lib.types.int;
        default = 1;
        description = "Intervalo em segundos entre verificações do processo cs2.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    # Pacotes do ecossistema de jogos e diagnósticos de GPU
    environment.systemPackages = with pkgs; [
      vulkan-tools
      vulkan-loader
      vulkan-validation-layers
      vulkan-extension-layer
      mesa
      mesa-demos
      gpu-viewer
      gamemode
      mangohud
      goverlay
      gamescope
      libratbag
      piper
      longshotLauncher
    ] ++ lib.optional cfg.cs2DpiSync.enable cs2MouseDpi;

    # Otimização GameMode
    programs.gamemode = {
      enable = true;
      settings = {
        general = { renice = 10; };
        gpu = {
          apply_gpu_optimisations = "accept-responsibility";
          gpu_device = 1;
          amd_performance_level = "high";
        };
      };
    };

    # Controle e OverDrive de GPU AMD (usa ppfeaturemask seguro padrão 0xfffd7fff)
    programs.corectrl.enable = true;
    hardware.amdgpu.overdrive.enable = true;

    # Permissões para GameMode (renice/GPU) e CoreCtrl sem pedir senha
    users.users.luan.extraGroups = [ "gamemode" "corectrl" ];

    # Drivers e aceleração gráfica 32-bit
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };

    # Steam e integração de periféricos
    programs.steam = {
      enable = true;
      remotePlay.openFirewall = true;
      dedicatedServer.openFirewall = false;
      gamescopeSession.enable = true;
    };

    hardware.steam-hardware.enable = true;

    # Variáveis de ambiente para desempenho gráfico e Proton
    environment.sessionVariables = {
      PROTON_USE_NTSYNC = "1";
      mesa_glthread = "true";
    };

    services.joycond.enable = true;
    services.ratbagd.enable = true;

    # Serviço de usuário para alternar DPI do Logitech PRO X automaticamente com o CS2
    systemd.user.services.cs2-mouse-dpi = lib.mkIf cfg.cs2DpiSync.enable {
      description = "Alterna automaticamente o perfil de DPI do mouse quando o CS2 abre e fecha";
      wantedBy = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      after = [ "graphical-session.target" ];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${cs2MouseDpi}/bin/cs2-mouse-dpi";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };

    # Otimizações de Kernel e módulos para jogos e emuladores
    boot.kernelModules = [ "ntsync" "binder_linux" ];
    boot.kernel.sysctl = {
      "vm.max_map_count" = 2147483642;
    };

    home-manager.users.luan.my.desktop.autostart = [
      "corectrl --minimize-systray"
    ];
  };
}
