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
          password_style = "random";
          screen_time_enabled = true;
          telemetry_enabled = false;
          polkit_agent = false;
          launch_apps_as_systemd_services = true;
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

        brightness = {
          enable_scheduled_brightness = true;
        };

        control_center = {
          hidden_tabs = [ "monitor" "power" "bluetooth" ];
          sidebar = "full";

          calendar = {
            show_events_card = false;
          };

          shortcuts = [
            { type = "wifi"; }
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
          default.path = "${../../images/wallpaper/1347180.png}";
        };

        lockscreen = {
          enabled = true;
          lock_before_suspend = true;
          fingerprint = false;
        };

        lockscreen_widgets = {
          enabled = false;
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

        widget = {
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
        };
      };
    };

    home.packages = [
      noctaliaAudioSinkCycle
      noctaliaVolumeIconSync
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
