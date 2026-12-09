{ config, lib, pkgs, inputs, ... }:

let
  cfg = config.my.experimental.noctalia;

  noctaliaAudioSinkCycle = pkgs.writeShellScriptBin "noctalia-audio-sink-cycle" ''
    set -euo pipefail

    direction="''${1:-next}"
    pw_dump="${pkgs.pipewire}/bin/pw-dump"
    jq_bin="${pkgs.jq}/bin/jq"
    wpctl_bin="${pkgs.wireplumber}/bin/wpctl"
    noctalia_bin="${pkgs.noctalia}/bin/noctalia"

    sinks_json="$("$pw_dump" | "$jq_bin" -c '
      [ .[]
        | select(.type == "PipeWire:Interface:Node" and .info.props["media.class"] == "Audio/Sink")
        | {
            id: .id,
            name: (.info.props["node.name"] // ""),
            desc: (.info.props["node.description"] // .info.props["node.nick"] // .info.props["node.name"] // "")
          }
      ] | sort_by(.id)
    ')"

    count="$(printf '%s' "$sinks_json" | "$jq_bin" 'length')"
    if [ "$count" -eq 0 ]; then
      exit 0
    fi

    current_id="$("$wpctl_bin" inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | awk 'NR==1 { gsub(/,/, "", $2); print $2 }')"
    current_idx="$(printf '%s' "$sinks_json" | "$jq_bin" --argjson cur "''${current_id:-0}" 'map(.id) | index($cur) // 0')"

    if [ "$count" -eq 1 ]; then
      target_idx="$current_idx"
    elif [ "$direction" = "prev" ] || [ "$direction" = "back" ]; then
      target_idx="$(( (current_idx - 1 + count) % count ))"
    else
      target_idx="$(( (current_idx + 1) % count ))"
    fi

    target_id="$(printf '%s' "$sinks_json" | "$jq_bin" -r ".[$target_idx].id")"
    target_info="$(printf '%s' "$sinks_json" | "$jq_bin" -r ".[$target_idx] | \"\(.name) \(.desc)\"")"

    if [ "$count" -gt 1 ]; then
      "$wpctl_bin" set-default "$target_id"
    fi

    if printf '%s' "$target_info" | grep -qi 'razer'; then
      desired='"headset"'
    else
      desired='""'
    fi

    "$noctalia_bin" msg config-set widget.volume.glyph "$desired" >/dev/null 2>&1 || true
  '';

  noctaliaVolumeIconSync = pkgs.writeShellScriptBin "noctalia-volume-icon-sync" ''
    set -euo pipefail

    pw_metadata="${pkgs.pipewire}/bin/pw-metadata"
    stdbuf_bin="${pkgs.coreutils}/bin/stdbuf"
    noctalia_bin="${pkgs.noctalia}/bin/noctalia"

    # Aguarda o socket IPC do Noctalia ficar pronto após o start da sessão
    for _ in $(seq 1 30); do
      if "$noctalia_bin" msg config-get widget.volume.glyph >/dev/null 2>&1; then
        break
      fi
      sleep 0.5
    done

    apply_for_sink() {
      local sink_line="$1"
      local desired current
      if printf '%s' "$sink_line" | grep -qi 'razer'; then
        desired="headset"
      else
        desired=""
      fi

      current="$("$noctalia_bin" msg config-get widget.volume.glyph 2>/dev/null | tr -d "'\"" || true)"
      if [ "$current" != "$desired" ]; then
        "$noctalia_bin" msg config-set widget.volume.glyph "\"$desired\"" >/dev/null 2>&1 || true
      fi
    }

    "$stdbuf_bin" -oL "$pw_metadata" -m 0 2>/dev/null | while IFS= read -r line; do
      case "$line" in
        *"key:'default.audio.sink'"*)
          apply_for_sink "$line"
          ;;
      esac
    done
  '';
  lockscreenAvatar = pkgs.runCommand "noctalia-lockscreen-avatar.png" {
    nativeBuildInputs = [ pkgs.imagemagick ];
  } ''
    magick ${../../images/profile/profile.jpg} \
      -resize 190x190^ -gravity center -extent 190x190 \
      \( -size 190x190 xc:black -fill white -draw "circle 94.5,94.5 94.5,0.5" \) \
      -alpha off -compose CopyOpacity -composite \
      -compose Over -background none -gravity center -extent 198x198 \
      \( -size 198x198 xc:none -fill none -stroke "rgba(205,214,244,0.75)" -strokewidth 4 -draw "circle 98.5,98.5 98.5,2.5" \) \
      -compose Over -composite \
      "$out"
  '';

  parseLogicalSize = m:
    let
      dims = builtins.match "([0-9]+)x([0-9]+).*" (m.mode or "");
      rawW = if dims != null then builtins.fromJSON (builtins.elemAt dims 0) else 1920;
      rawH = if dims != null then builtins.fromJSON (builtins.elemAt dims 1) else 1080;
      scaleStr = m.scale or "1";
      scale =
        if builtins.match "[0-9]+(\\.[0-9]+)?" scaleStr != null
        then builtins.fromJSON scaleStr
        else 1.0;
    in {
      width = (rawW * 1.0) / (scale * 1.0);
      height = (rawH * 1.0) / (scale * 1.0);
    };

  lockscreenMonitors = config.my.hyprland.monitors;

  mkLockscreenWidgetsForMonitor = m:
    let
      size = parseLogicalSize m;
      cx = size.width / 2.0;
      midY = size.height / 2.0;
      out = m.output;
      base = {
        output = out;
        placement_width = size.width;
        placement_height = size.height;
        rotation = 0.0;
        enabled = true;
      };
    in {
      order = [
        "lockscreen-clock@${out}"
        "lockscreen-date@${out}"
        "lockscreen-avatar@${out}"
        "lockscreen-user@${out}"
        "lockscreen-login-box@${out}"
      ];
      widgets = {
        "lockscreen-clock@${out}" = base // {
          type = "clock";
          inherit cx;
          cy = midY - 200.0;
          box_width = 500.0;
          box_height = 104.0;
          settings = {
            clock_style = "digital";
            format = "{:%H:%M:%S}";
            center_text = true;
            font_family = "JetBrainsMono Nerd Font";
            color = "primary";
            shadow = true;
            background = false;
          };
        };

        "lockscreen-date@${out}" = base // {
          type = "clock";
          inherit cx;
          cy = midY - 108.0;
          box_width = 520.0;
          box_height = 38.0;
          settings = {
            clock_style = "digital";
            format = "{:%A, %d de %B}";
            center_text = true;
            font_family = "JetBrainsMono Nerd Font";
            color = "on_surface_variant";
            shadow = true;
            background = false;
          };
        };

        "lockscreen-avatar@${out}" = base // {
          type = "sticker";
          inherit cx;
          cy = midY - 10.0;
          box_width = 99.0;
          box_height = 99.0;
          settings = {
            image_path = "${lockscreenAvatar}";
            opacity = 1.0;
            background = false;
          };
        };

        "lockscreen-user@${out}" = base // {
          type = "label";
          inherit cx;
          cy = midY + 68.0;
          box_width = 0.0;
          box_height = 0.0;
          settings = {
            title = config.home.username;
            description = "";
            font_family = "JetBrainsMono Nerd Font";
            color = "primary";
            opacity = 1.0;
            shadow = true;
            background = false;
          };
        };

        "lockscreen-login-box@${out}" = base // {
          type = "login_box";
          inherit cx;
          cy = midY + 138.0;
          settings = {
            layout = "compact";
            center_password_text = true;
            background_color = "surface_container";
            background_opacity = 0.88;
            background_radius = 12.0;
            input_opacity = 1.0;
            input_radius = 8.0;
            show_caps_lock = true;
            show_keyboard_layout = false;
            show_login_button = false;
            show_password_reveal = false;
            show_unlock_hint = false;
          };
        };
      };
    };

  lockscreenBuilt = map mkLockscreenWidgetsForMonitor lockscreenMonitors;
  lockscreenWidgetOrder = lib.concatMap (x: x.order) lockscreenBuilt;
  lockscreenWidgetsMap = lib.foldl' (acc: x: acc // x.widgets) { } lockscreenBuilt;
in
{
  imports = [
    inputs.luciole.homeModules.default
  ];

  options.my.experimental.noctalia = {
    enable = lib.mkEnableOption "Experimental Noctalia desktop experience (Noctalia Shell + Luciole Files)";
    isLaptop = lib.mkEnableOption "Laptop-specific Noctalia adjustments (battery/bluetooth/power-profile visibility and laptop idle timeouts)";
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
          password_style = "random";
          screen_time_enabled = true;
          telemetry_enabled = false;
          polkit_agent = false;
          launch_apps_as_systemd_services = true;
          umbriel_audio_provider_enabled = lib.mkIf cfg.umbriel.enable true;
          umbriel_overview_close_on_launch_enabled = lib.mkIf cfg.umbriel.enable true;

          greeter_sync = {
            auto_sync = true;
          };

          launcher = {
            categories = false;
            compact = true;
            layout = "simple";

            providers = {
              panels.global = false;
              session.global = true;
            };
          };

          panel = {
            control_center_placement = "floating";
            control_center_position = "top_right";
            session_placement = "floating";
            wallpaper_placement = "floating";
          };
        };

        plugins = {
          enabled = [ "noctalia/bitwarden" ];
        };

        plugin_settings = {
          "noctalia/bitwarden" = {
            vault_timeout = "never";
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
              members =
                [
                  "tray"
                  "notifications"
                  "clipboard"
                ]
                ++ lib.optionals cfg.isLaptop [ "bluetooth" ]
                ++ [
                  "network"
                  "volume"
                  "brightness"
                ]
                ++ lib.optionals cfg.isLaptop [ "battery" ]
                ++ [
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

        brightness = {
          enable_scheduled_brightness = true;
        };

        control_center = {
          hidden_tabs = [ "monitor" ] ++ lib.optionals (!cfg.isLaptop) [ "power" "bluetooth" ];
          sidebar = "full";

          calendar = {
            show_events_card = false;
          };

          shortcuts =
            [ { type = "wifi"; } ]
            ++ lib.optionals cfg.isLaptop [
              { type = "bluetooth"; }
              { type = "power-profile"; }
            ]
            ++ [
              { type = "caffeine"; }
              { type = "nightlight"; }
              { type = "notification"; }
            ];
        };

        desktop_widgets = {
          enabled = false;
        };

        location = {
          auto_locate = true;
        };

        nightlight = {
          enabled = true;
        };

        theme = {
          mode = "dark";
          source = "wallpaper";
          builtin = "Catppuccin";
          community_palette = "Oxocarbon";
          wallpaper_scheme = "m3-content";

          templates = {
            enable_builtin_templates = true;
            builtin_ids = [ "btop" "gtk3" "gtk4" "hyprland" "luciole" "qt" ]
              ++ lib.optionals cfg.umbriel.enable [ "umbriel" ];
          };
        };

        wallpaper = {
          directory = "${../../images/wallpaper}";
          default.path = "${../../images/wallpaper/1119050.jpg}";
        };

        lockscreen = {
          enabled = true;
          lock_before_suspend = true;
          fingerprint = false;
          blurred_desktop = false;
          wallpaper = "${../../images/wallpaper/1119050.jpg}";
          blur_intensity = 0.25;
          tint_intensity = 0.2;
          tint_color = "surface";
          transition = [ "fade" ];
          transition_duration = 350.0;
        };

        lockscreen_widgets = {
          enabled = lockscreenMonitors != [ ];
          schema_version = 2;
          widget_order = lockscreenWidgetOrder;
          widget = lockscreenWidgetsMap;
        };

        hooks = {
          session_locked = [ "stop-screensaver" ];
        };

        idle = {
          behavior_order =
            [ "screensaver" "lock" "screen-off" ]
            ++ lib.optionals cfg.isLaptop [ "suspend" ];

          behavior =
            let
              idleCfg = config.my.hypridle;
              screensaverCmd =
                if idleCfg.dimOnIdle
                then "brightnessctl -s set ${idleCfg.dimLevel}; run-screensaver"
                else "run-screensaver";
              screensaverResumeCmd =
                if idleCfg.dimOnIdle
                then "brightnessctl -r || brightnessctl set ${idleCfg.resumeBrightness}; stop-screensaver"
                else "stop-screensaver";
            in
            {
              screensaver = {
                enabled = true;
                timeout = idleCfg.screensaverTimeout;
                action = "command";
                command = screensaverCmd;
                resume_command = screensaverResumeCmd;
              };
              lock = {
                enabled = true;
                timeout = idleCfg.lockTimeout;
                action = "lock";
              };
              screen-off = {
                enabled = true;
                timeout = idleCfg.dpmsTimeout;
                action = "screen_off";
              };
            }
            // lib.optionalAttrs cfg.isLaptop {
              suspend = {
                enabled = true;
                timeout = idleCfg.suspendTimeout;
                action = "suspend";
              };
            };
        };

        widget =
          {
            clock = {
              anchor = true;
              format = "{:%D} {:%H:%M:%S}";
            };

            "control-center" = {
              glyph = "circle-dashed-letter-l";
            };

            launcher = {
              enabled = false;
            };

            media = {
              album_art_only = true;
              art_size = 26;
              hide_when_idle = true;
              hide_when_no_media = true;
              max_length = 86;
              min_length = 3;
              show_progress = true;
            };

            network = {
              glyph_position = "after";
              show_label = false;
            };

            notifications = {
              hide_when_no_unread = true;
            };

            tray = {
              peek = true;
            };

            volume = {
              show_label = false;
              actions = {
                back = "exec noctalia-audio-sink-cycle prev";
                forward = "exec noctalia-audio-sink-cycle next";
              };
            };

            wallpaper = {
              enabled = false;
            };
          }
          // lib.optionalAttrs cfg.isLaptop {
            battery = {
              show_label = true;
            };
            bluetooth = {
              show_label = false;
            };
          };
      };
    };

    home.packages = [
      noctaliaAudioSinkCycle
      noctaliaVolumeIconSync
      pkgs.bitwarden-cli
      pkgs.wtype
    ];

    systemd.user.services.noctalia-volume-icon-sync = {
      Unit = {
        Description = "Sincroniza o ícone do widget de volume do Noctalia com o dispositivo de saída PipeWire";
        PartOf = [ "noctalia.service" ];
        After = [ "noctalia.service" "wireplumber.service" ];
      };
      Service = {
        ExecStart = "${noctaliaVolumeIconSync}/bin/noctalia-volume-icon-sync";
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install = {
        WantedBy = [ "noctalia.service" ];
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
