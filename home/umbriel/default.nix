{ config, lib, pkgs, ... }:

let
  cfgNoctalia = config.my.experimental.noctalia;
  cfg = cfgNoctalia.umbriel;
  cfgDesktop = config.my.desktop;

  tomlFormat = pkgs.formats.toml { };

  monitors = cfgDesktop.monitors;
  monitorNames = map (m: m.output) monitors;
  primaryMonitor = if monitors != [ ] then (builtins.head monitors).output else "";

  # Mapeamento explícito de workspace -> monitor (ex: 1,3 -> HDMI-A-1; 2,4 -> HDMI-A-2)
  explicitWsMonitor = builtins.listToAttrs (map (w: {
    name = w.workspace;
    value = w.monitor;
  }) cfgDesktop.workspaces);

  explicitWsMonitors = lib.unique (map (w: w.monitor) cfgDesktop.workspaces);
  hasPinnedWorkspaces = builtins.length explicitWsMonitors > 1 && monitors != [ ];

  # Distribui workspaces 1..10 pelos monitores quando há bindings explícitos de multi-monitor
  workspaceNumbers = builtins.genList (i: toString (i + 1)) 10;

  monitorForWorkspace = wsStr:
    if explicitWsMonitor ? ${wsStr} then
      explicitWsMonitor.${wsStr}
    else
      let
        idx = (lib.toInt wsStr) - 1;
        monIdx = lib.mod idx (builtins.length monitorNames);
      in
      builtins.elemAt monitorNames monIdx;

  workspacesForMonitor = monName:
    builtins.filter (wsStr: monitorForWorkspace wsStr == monName) workspaceNumbers;

  parsePosition = pos:
    let
      parts = lib.splitString "x" pos;
    in
    if builtins.length parts == 2 && builtins.match "-?[0-9]+" (builtins.elemAt parts 0) != null && builtins.match "-?[0-9]+" (builtins.elemAt parts 1) != null
    then [ (lib.toInt (builtins.elemAt parts 0)) (lib.toInt (builtins.elemAt parts 1)) ]
    else null;

  mapMode = mode:
    if mode == "preferred" then null
    else if mode == "highrr" then "highest_refresh"
    else if mode == "highres" then "highest_resolution"
    else mode;

  buildOutputConfig = idx: m:
    let
      mappedMode = mapMode m.mode;
      parsedPos = parsePosition m.position;
      parsedScale =
        if m.scale != "auto" && builtins.match "[0-9]+(\\.[0-9]+)?" m.scale != null
        then builtins.fromJSON m.scale
        else null;
      pinnedList = if hasPinnedWorkspaces then workspacesForMonitor m.output else [ ];
    in
    {
      name = m.output;
      value =
        {
          vrr = "fullscreen";
          direct_scanout = true;
          cyclic_workspaces = true;
          workspace_axis = "horizontal";
        }
        // lib.optionalAttrs (idx == 0) {
          focus_at_startup = true;
        }
        // lib.optionalAttrs (mappedMode != null) {
          mode = mappedMode;
        }
        // lib.optionalAttrs (parsedPos != null) {
          position = parsedPos;
        }
        // lib.optionalAttrs (parsedScale != null) {
          scale = parsedScale;
        }
        // lib.optionalAttrs (pinnedList != [ ]) {
          workspaces = pinnedList;
        };
    };

  outputConfigs = builtins.listToAttrs (lib.imap0 buildOutputConfig monitors);

  # Gera atalhos Mod+1..0 e Mod+Shift+1..0 espelhando o Hyprland (incluindo salto direto entre monitores)
  workspaceBinds = builtins.listToAttrs (lib.concatMap (i:
    let
      wsStr = toString i;
      key = if i == 10 then "0" else wsStr;
      selector =
        if hasPinnedWorkspaces
        then "--name ${wsStr} --output ${monitorForWorkspace wsStr}"
        else wsStr;
    in
    [
      {
        name = "Mod+${key}";
        value = {
          action = "workspace-switch ${selector}";
          repeat = false;
        };
      }
      {
        name = "Mod+Shift+${key}";
        value = {
          action = "window-move-to-workspace ${selector}";
          repeat = false;
        };
      }
    ]
  ) (builtins.genList (x: x + 1) 10));

  terminal = "alacritty";
  fileManagerCmd = "luciole";
  browser = "chromium";
  editor = "code";

  umbrielSettings = {
    # Inclui shader oficial de transição de workspace e as cores geradas pelo Noctalia
    include = {
      files = [
        "${pkgs.umbriel}/share/umbriel/effects/animation/workspace_wipe/effect.toml"
      ];
      optional.files = [
        "~/.config/umbriel/noctalia.toml"
      ];
    };

    general =
      {
        # O Noctalia Shell já inicia automaticamente via systemd (graphical-session.target)
        autostart = cfgDesktop.autostart;
        xwayland = true;
        xwayland_native_resolution = true;
        xwayland_xsettings = true;
        show_cheatsheet = false;
      }
      // lib.optionalAttrs (primaryMonitor != "") {
        xwayland_primary_output = primaryMonitor;
      };

    layout = {
      mode = "dwindle";
      gap = 8;
      extent_presets = [ 0.333 0.5 0.667 ];
      dwindle = {
        preserve_split = true;
      };
      scrolling = {
        default_extent_fraction = 0.5;
      };
    };

    animation.workspaces = {
      enabled = true;
      style = "reveal";
      effect = "workspace_wipe";
      duration_ms = 300;
      curve = "easeout";
    };

    appearance = {
      prefer_no_csd = true;
      border_width = 2;
      corner_radius = 8;

      blur = {
        enabled = true;
        optimized = true;
        passes = 2;
        radius = 3;
        noise = 0.02;
        brightness = 0.9;
        contrast = 0.9;
        saturation = 1.1;
      };

      shadow = {
        enabled = true;
        softness = 12;
        offset_x = 0;
        offset_y = 2;
      };
    };

    input = {
      keyboard = {
        layout = cfgDesktop.keyboard.layout;
        variant = cfgDesktop.keyboard.variant;
        options = "grp:alt_shift_toggle";
        numlock_toggle = true;
      };

      mouse = {
        accel_profile = "flat";
        sensitivity = 0.0;
      };

      touchpad = {
        natural_scroll = true;
        tap = true;
      };

      focus = {
        follows_mouse = "sloppy";
      };

      cursor = {
        theme = "Bibata-Modern-Classic";
        size = 24;
        hardware_cursor = true;
      };
    };

    events = {
      lid_close = "noctalia msg session lock";
    };

    keybinds =
      {
        # Binds básicas (espelhando home/hyprland/lua/keybinds.lua)
        "Mod+Return" = { action = "spawn ${terminal}"; repeat = false; };
        "Mod+Q" = { action = "window-close"; repeat = false; };
        "Mod+Space" = { action = "spawn noctalia msg panel-toggle launcher"; repeat = false; };
        "Mod+T" = { action = "window-toggle-floating"; repeat = false; };
        "Print" = { action = "spawn screenshot smart"; repeat = false; };
        "Mod+Home" = { action = "spawn noctalia msg panel-toggle wallpaper"; repeat = false; };
        "Mod+R" = { action = "config-reload"; repeat = false; };
        "Mod+L" = { action = "spawn noctalia msg session lock"; repeat = false; };
        "Mod+Alt+Q" = { action = "spawn noctalia msg bar-toggle"; repeat = false; };
        "Mod+N" = { action = "spawn noctalia msg panel-toggle control-center"; repeat = false; };
        "Mod+Comma" = { action = "spawn noctalia msg settings-toggle"; repeat = false; };

        # Controles de áudio, mídia, brilho e bloqueio (ativos mesmo com tela bloqueada)
        "XF86AudioRaiseVolume" = { action = "spawn noctalia msg volume-up"; allow_when_locked = true; };
        "XF86AudioLowerVolume" = { action = "spawn noctalia msg volume-down"; allow_when_locked = true; };
        "XF86AudioMute" = { action = "spawn noctalia msg volume-mute"; allow_when_locked = true; repeat = false; };
        "XF86AudioMicMute" = { action = "spawn noctalia msg mic-mute"; allow_when_locked = true; repeat = false; };
        "XF86AudioPlay" = { action = "spawn noctalia msg media toggle"; allow_when_locked = true; repeat = false; };
        "XF86AudioNext" = { action = "spawn noctalia msg media next"; allow_when_locked = true; };
        "XF86AudioPrev" = { action = "spawn noctalia msg media previous"; allow_when_locked = true; };
        "XF86MonBrightnessUp" = { action = "spawn noctalia msg brightness-up"; allow_when_locked = true; };
        "XF86MonBrightnessDown" = { action = "spawn noctalia msg brightness-down"; allow_when_locked = true; };
        "XF86KbdBrightnessUp" = { action = "spawn brightnessctl -d *::kbd_backlight set +10%"; allow_when_locked = true; };
        "XF86KbdBrightnessDown" = { action = "spawn brightnessctl -d *::kbd_backlight set 10%-"; allow_when_locked = true; };
        "XF86ScreenSaver" = { action = "spawn noctalia msg session lock"; allow_when_locked = true; repeat = false; };

        # Nota: Mod+Left-Drag (mover janela) e Mod+Right-Drag (redimensionar janela) são nativos no Umbriel.

        # Binds de janela e foco
        "Mod+P" = { action = "window-toggle-pinned"; repeat = false; };
        "Mod+F" = { action = "window-toggle-fullscreen"; repeat = false; };
        "Mod+Alt+F" = { action = "window-toggle-maximize-to-edges"; repeat = false; };

        "Mod+Left" = "window-focus-or-output-left";
        "Mod+Right" = "window-focus-or-output-right";
        "Mod+Up" = "window-focus-or-output-up";
        "Mod+Down" = "window-focus-or-output-down";

        "Mod+Shift+Left" = "window-swap-left";
        "Mod+Shift+Right" = "window-swap-right";
        "Mod+Shift+Up" = "window-swap-up";
        "Mod+Shift+Down" = "window-swap-down";

        # Navegação de workspaces e switcher
        "Mod+Tab" = { action = "workspace-next"; repeat = false; };
        "Alt+Tab" = { action = "spawn noctalia msg window-switcher hold"; repeat = false; };
        "Alt+Shift+Tab" = { action = "spawn noctalia msg window-switcher hold reverse"; repeat = false; };
        "Mod+WheelDown" = { action = "workspace-next"; cooldown_ms = 150; };
        "Mod+WheelUp" = { action = "workspace-previous"; cooldown_ms = 150; };

        # Lançadores de aplicativos (idênticos ao Hyprland)
        "Mod+E" = { action = "spawn ${fileManagerCmd}"; repeat = false; };
        "Mod+B" = { action = "spawn ${browser}"; repeat = false; };
        "Mod+Shift+B" = { action = "spawn ${browser} --incognito"; repeat = false; };
        "Mod+A" = { action = "spawn antigravity-ide"; repeat = false; };
        "Mod+C" = { action = "spawn ${editor}"; repeat = false; };
        "Mod+BracketLeft" = { action = "spawn ${terminal} -e btop"; repeat = false; };
        "Mod+Shift+O" = { action = "spawn obsidian --disable-gpu"; repeat = false; };
        "Mod+Shift+M" = { action = "spawn spotify"; repeat = false; };
        "Mod+V" = { action = "spawn vesktop"; repeat = false; };
        "Mod+S" = { action = "spawn steam"; repeat = false; };

        # Extras úteis do Umbriel (não conflitam com nenhum atalho do Hyprland)
        "Mod+O" = { action = "overview-toggle"; repeat = false; };
        "Mod+Alt+T" = { action = "layout-toggle-split"; repeat = false; };
        "Mod+Alt+L" = { action = "workspace-set-layout toggle dwindle scrolling"; repeat = false; };
        "Mod+F1" = { action = "cheatsheet-toggle"; repeat = false; };
        "Mod+Shift+Escape" = { action = "shortcuts-inhibit-toggle"; allow_when_inhibited = true; repeat = false; };
      }
      // workspaceBinds;

    window_rule = [
      {
        blur = true;
        blur_optimized = true;
      }
      {
        match.app_id = "^dev\\.noctalia\\.Noctalia$";
        default_floating = true;
        default_floating_size_px = {
          width = 1020;
          height = 900;
        };
      }
      {
        match.app_id = "^dev\\.noctalia\\.UmbrielSharePicker$";
        default_floating = true;
        default_floating_size_px = {
          width = 800;
          height = 600;
        };
      }
      {
        match.title = "^(Picture-in-Picture|Picture in picture)$";
        default_floating = true;
        default_maximize = false;
        default_position = {
          x = 20;
          y = 20;
          anchor = "bottom_right";
        };
      }
      {
        match.app_id = "^screensaver$";
        default_fullscreen = true;
      }
    ]
    ++ map (m: {
      match.app_id = "^screensaver-${m.output}$";
      default_output = m.output;
      default_fullscreen = true;
    }) monitors;

    layer_rule = [
      {
        match.namespace = "^noctalia-(bar-[^\"]+|notification|dock|panel|attached-panel|osd|window-switcher|desktop-widget-[^\"]*)$";
        blur = true;
        blur_ignore_alpha = 0.5;
        blur_popups = true;
      }
      {
        match.namespace = "^noctalia-(notification|dock|panel|attached-panel|osd|window-switcher)$";
        blur_optimized = false;
      }
    ];
  }
  // lib.optionalAttrs (outputConfigs != { }) {
    output = outputConfigs;
  };

  rawUmbrielConfig = tomlFormat.generate "umbriel-config-raw.toml" umbrielSettings;

  # Validação estática da configuração do Umbriel no build usando o próprio binário
  validatedUmbrielConfig = pkgs.runCommand "umbriel-config.toml" {
    nativeBuildInputs = [ pkgs.umbriel ];
  } ''
    cp ${rawUmbrielConfig} $out
    HOME="$TMPDIR" XDG_CONFIG_HOME="$TMPDIR" ${pkgs.umbriel}/bin/umbriel config validate -c "$out"
  '';
in
{
  options.my.experimental.noctalia.umbriel = {
    enable = lib.mkEnableOption "Experimental Umbriel Wayland compositor configuration mirroring Hyprland keybinds";
  };

  config = lib.mkIf (cfgNoctalia.enable && cfg.enable) {
    xdg.configFile."umbriel/config.toml".source = validatedUmbrielConfig;
  };
}
