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

          panel = {
            control_center_placement = "floating";
            control_center_position = "top_right";
            session_placement = "floating";
            wallpaper_placement = "floating";
          };
        };

        bar.default = {
          background_opacity = 0.0;
          border_width = 0.0;
          compositor_blur = false;
          concave_edge_corners = false;
          contact_shadow = false;
          shadow = false;
          font_family = "JetBrainsMono Nerd Font";
          margin_edge = 6;
          margin_ends = 6;
          padding = 0;
          panel_overlap = 0;
          thickness = 34;

          capsule = true;
          capsule_fill = "surface_container";
          capsule_opacity = 0.75;
          capsule_border = "outline_variant";
          capsule_border_width = 1.0;
          capsule_padding = 12.0;
          capsule_radius = 12.0;
          capsule_thickness = 1.0;

          center = [ "group:center" ];
          end = [ "group:g1" ];

          capsule_group = [
            {
              id = "center";
              enabled = true;
              accordion = false;
              accordion_direction = "end";
              members = [ "clock" "media" ];
              fill = "surface_container";
              opacity = 0.75;
              border = "outline_variant";
              border_width = 1.0;
              padding = 12.0;
              radius = 12.0;
              widget_spacing = 10;
            }
            {
              id = "g1";
              enabled = true;
              accordion = false;
              accordion_direction = "end";
              members = [
                "tray"
                "notifications"
                "clipboard"
                "network"
                "volume"
                "brightness"
                "control-center"
                "session"
              ];
              fill = "surface_container";
              opacity = 0.75;
              border = "outline_variant";
              border_width = 1.0;
              padding = 12.0;
              radius = 12.0;
            }
          ];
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
