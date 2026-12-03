{ config, lib, pkgs, inputs, ... }:

let
  cfg = config.my.experimental.noctalia;
in
{
  imports = [
    inputs.luciole.homeModules.default
  ];

  options.my.experimental.noctalia = {
    enable = lib.mkEnableOption "Experimental Noctalia desktop experience (Noctalia Shell + Luciole Files)";
  };

  config = lib.mkIf cfg.enable {
    # Desativa componentes da stack anterior para evitar conflitos (bar, notificações, launcher, lock, idle, wallpaper)
    my.quickshell.enable = lib.mkForce false;
    my.hyprland.desktopShell = lib.mkForce "noctalia";
    services.mako.enable = lib.mkForce false;
    programs.vicinae.enable = lib.mkForce false;
    programs.hyprlock.enable = lib.mkForce false;
    services.hypridle.enable = lib.mkForce false;
    wallpaper.enable = lib.mkForce false;

    # Noctalia Shell v5 (serviço systemd do usuário integrado ao graphical-session.target via UWSM)
    programs.noctalia = {
      enable = true;
      package = pkgs.noctalia;
      systemd.enable = true;
      checkConfig = true;

      settings = {
        shell = {
          font_family = "Ubuntu Nerd Font";
          avatar_path = "${../../images/profile/profile.jpg}";
          circular_avatar = true;
          telemetry_enabled = false;
          polkit_agent = false;
          launch_apps_as_systemd_services = true;

          greeter_sync = {
            auto_sync = true;
          };
        };

        theme = {
          mode = "dark";
          source = "builtin";
          builtin = "Catppuccin";

          templates = {
            enable_builtin_templates = true;
            builtin_ids = [ "luciole" ];
          };
        };

        wallpaper = {
          directory = "${../../images/wallpaper}";
          default.path = "${../../images/wallpaper/1119050.jpg}";
        };

        lockscreen = {
          enabled = true;
          lock_before_suspend = true;
        };

        idle = {
          behavior = {
            lock = {
              enabled = true;
              timeout = 2500;
              action = "lock";
            };
            screen-off = {
              enabled = true;
              timeout = 2530;
              action = "screen_off";
            };
          };
        };
      };
    };

    # Luciole (Noctalia Files)
    programs.luciole = {
      enable = true;
      checkConfig = true;
    };

    # Define Luciole como gerenciador de arquivos padrão para diretórios
    xdg.mimeApps = {
      enable = true;
      defaultApplications = {
        "inode/directory" = [ "dev.noctalia.luciole.desktop" ];
      };
    };

    home.sessionVariables = {
      TERMINAL = "alacritty";
    };
  };
}
