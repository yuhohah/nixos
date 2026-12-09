{ config, lib, pkgs, ... }:

let
  cfg = config.my.system.greetd;

  hmDesktop =
    if (config.home-manager.users ? ${cfg.user}) && (config.home-manager.users.${cfg.user} ? my)
    then config.home-manager.users.${cfg.user}.my.desktop
    else {
      keyboard = { layout = "us"; variant = "intl"; };
      monitors = [ ];
    };

  noctaliaOutputLayout = lib.concatMapStringsSep "; " (m:
    "${m.output}:${builtins.replaceStrings [ "x" ] [ "," ] (m.position or "0x0")}"
  ) cfg.monitors;

  noctaliaOutputScales = lib.concatMapStringsSep "; " (m:
    "${m.output}:${m.scale or "1"}"
  ) cfg.monitors;

  parseRefreshRate = m:
    let
      match = builtins.match ".*@([0-9]+(\\.[0-9]+)?)" (m.mode or "");
    in
    if match == null
    then null
    else
      let
        hz = builtins.fromJSON (builtins.elemAt match 0);
      in
      "${m.output}:${toString (builtins.floor (hz + 0.5))}";

  noctaliaRefreshEntries = lib.filter (x: x != null) (map parseRefreshRate cfg.monitors);
  noctaliaOutputRefreshRate = lib.concatStringsSep "; " noctaliaRefreshEntries;

  noctaliaWallpaperAttrs = {
    path = "${cfg.background}";
    fill_mode = "crop";
    blur = 0.25;
    tint = 0.2;
  };

  noctaliaOutputWallpapers = builtins.listToAttrs (map (m: {
    name = m.output;
    value = noctaliaWallpaperAttrs;
  }) cfg.monitors);
in
{
  options.my.system.greetd = {
    enable = lib.mkEnableOption "Greetd / Noctalia Greeter Config";
    user = lib.mkOption {
      type = lib.types.str;
      default = "luan";
      description = "Default login user pre-selected by the greeter.";
    };
    defaultSession = lib.mkOption {
      type = lib.types.str;
      default = "Umbriel";
      description = "Default session pre-selected by the Noctalia greeter.";
    };
    background = lib.mkOption {
      type = lib.types.path;
      default = ../../images/wallpaper/1119050.jpg;
      description = "Wallpaper path rendered with blur and tint on the Noctalia login greeter.";
    };
    avatar = lib.mkOption {
      type = lib.types.path;
      default = ../../images/profile/profile.jpg;
      description = "Profile picture registered in AccountsService for the Noctalia login greeter.";
    };
    keyboard = {
      layout = lib.mkOption {
        type = lib.types.str;
        default = hmDesktop.keyboard.layout;
        description = "XKB keyboard layout(s) used on the login screen.";
      };
      variant = lib.mkOption {
        type = lib.types.str;
        default = hmDesktop.keyboard.variant;
        description = "XKB keyboard variant(s) used on the login screen.";
      };
    };
    monitors = lib.mkOption {
      type = lib.types.listOf (lib.types.attrsOf lib.types.str);
      default = hmDesktop.monitors;
      description = "Monitor definitions applied to Noctalia Greeter layout, scale, refresh rate, and wallpaper.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.displayManager.noctalia-greeter = {
      enable = lib.mkDefault true;
      passwordlessSyncUsers = [ cfg.user ];
      cursorTheme = {
        package = pkgs.bibata-cursors;
        name = "Bibata-Modern-Classic";
      };
      settings = {
        user.default = cfg.user;
        session.default = cfg.defaultSession;
        cursor.size = 24;
        keyboard = {
          layout = cfg.keyboard.layout;
          variant = cfg.keyboard.variant;
          options = "grp:alt_shift_toggle";
        };
        appearance = {
          scheme = "Synced";
          theme_mode = "dark";
          font_family = "Ubuntu Nerd Font";
          password_style = "random";
          corner_radius_scale = 1.0;
          hide_logo = true;
          scheme_selector_position = "hidden";
          power_buttons_position = "bottom-right";

          # Paleta Material 3 escura (m3-content) gerada pelo Noctalia a partir do wallpaper do desktop
          palette = {
            primary = "#e4b5ff";
            on_primary = "#4e0377";
            secondary = "#dbbbeb";
            on_secondary = "#3e274d";
            tertiary = "#ffafd5";
            on_tertiary = "#620142";
            error = "#ffb4ab";
            on_error = "#690005";
            surface = "#161218";
            on_surface = "#eadfe9";
            surface_variant = "#231e25";
            on_surface_variant = "#cfc2d2";
            outline = "#4d4450";
            shadow = "#000000";
            hover = "#ffafd5";
            on_hover = "#620142";
          };

          wallpaper = noctaliaWallpaperAttrs;
        }
        // lib.optionalAttrs (cfg.monitors != [ ]) {
          # Duplica blur/tint por conector para não ser sobrescrito pelas entradas por saída do sync.toml
          wallpapers = noctaliaOutputWallpapers;
        };
        clock = {
          enabled = true;
          position = "above-panel";
          time_format = "{:%H:%M}";
          date_format = "{:%A, %d de %B}";
          time_font_size = 64;
          date_font_size = 16;
        };
      }
      // lib.optionalAttrs (cfg.monitors != [ ]) {
        output = {
          layout = noctaliaOutputLayout;
          scales = noctaliaOutputScales;
        }
        // lib.optionalAttrs (noctaliaRefreshEntries != [ ]) {
          refresh_rate = noctaliaOutputRefreshRate;
        };
      };
    };

    # Registra o avatar declarativo no AccountsService antes do greetd iniciar (o greeter lê IconFile dali)
    systemd.services.noctalia-greeter-avatar = lib.mkIf config.services.displayManager.noctalia-greeter.enable {
      description = "Sincroniza o avatar do usuário no AccountsService para o Noctalia Greeter";
      after = [ "accounts-daemon.service" ];
      requires = [ "accounts-daemon.service" ];
      before = [ "greetd.service" ];
      wantedBy = [ "graphical.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "sync-greeter-avatar" ''
          set -euo pipefail
          user_path="$(${pkgs.systemd}/bin/busctl --system --json=short call \
            org.freedesktop.Accounts \
            /org/freedesktop/Accounts \
            org.freedesktop.Accounts \
            FindUserByName s ${lib.escapeShellArg cfg.user} \
            | ${pkgs.jq}/bin/jq -r '.data[0]')"
          ${pkgs.systemd}/bin/busctl --system call \
            org.freedesktop.Accounts \
            "$user_path" \
            org.freedesktop.Accounts.User \
            SetIconFile s ${lib.escapeShellArg "${cfg.avatar}"}
        '';
      };
    };

    environment.sessionVariables = {
      GTK_THEME = "Adwaita-dark";
      MOZ_ENABLE_WAYLAND = "1";
      QT_QPA_PLATFORM = "wayland";
      QT_STYLE_OVERRIDE = "adwaita-dark";
    };
  };
}
