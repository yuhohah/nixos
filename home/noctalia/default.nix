{ config, lib, pkgs, inputs, ... }:

let
  cfg = config.my.experimental.noctalia;

  noctaliaAudioSinkCycle = pkgs.writeShellScriptBin "noctalia-audio-sink-cycle" ''
    set -euo pipefail

    direction="''${1:-next}"
    pw_dump="${pkgs.pipewire}/bin/pw-dump"
    jq_bin="${pkgs.jq}/bin/jq"
    wpctl_bin="${pkgs.wireplumber}/bin/wpctl"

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

    if [ "$count" -gt 1 ]; then
      "$wpctl_bin" set-default "$target_id"
    fi
    ${lib.optionalString cfg.razerHeadsetIconSync ''
    target_info="$(printf '%s' "$sinks_json" | "$jq_bin" -r ".[$target_idx] | \"\(.name) \(.desc)\"")"
    if printf '%s' "$target_info" | grep -qi 'razer'; then
      desired='"headset"'
    else
      desired='""'
    fi

    "${pkgs.noctalia}/bin/noctalia" msg config-set widget.volume.glyph "$desired" >/dev/null 2>&1 || true
    ''}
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

  noctaliaNetworkTools = pkgs.writeShellScriptBin "noctalia-network-tools" ''
    set -euo pipefail

    export PATH="${lib.makeBinPath [
      pkgs.coreutils
      pkgs.curl
      pkgs.gawk
      pkgs.gnugrep
      pkgs.gnused
      pkgs.iproute2
      pkgs.networkmanager
      pkgs.procps
      pkgs.qrencode
    ]}:$PATH"

    runtime_dir="''${XDG_RUNTIME_DIR:-/tmp}/noctalia-network-tools"
    pid_file="$runtime_dir/speedtest.pid"

    ensure_runtime_dir() {
      mkdir -p "$runtime_dir"
      chmod 700 "$runtime_dir" 2>/dev/null || true
    }

    get_active_conn() {
      local line raw_type
      line="$(nmcli -t -f TYPE,DEVICE,NAME connection show --active 2>/dev/null | grep -E '^(802-11-wireless|802-3-ethernet|wifi|ethernet):' | head -n1 || true)"
      ACTIVE_TYPE="none"
      ACTIVE_IFACE=""
      ACTIVE_NAME=""
      if [ -n "$line" ]; then
        raw_type="$(printf '%s' "$line" | cut -d: -f1)"
        ACTIVE_IFACE="$(printf '%s' "$line" | cut -d: -f2)"
        ACTIVE_NAME="$(printf '%s' "$line" | cut -d: -f3- | sed 's/\\:/:/g; s/\\\\/\\/g')"
        case "$raw_type" in
          802-11-wireless|wifi) ACTIVE_TYPE="wifi" ;;
          802-3-ethernet|ethernet) ACTIVE_TYPE="ethernet" ;;
        esac
      fi
    }

    get_vpn_conn() {
      local line
      line="$(nmcli -t -f TYPE,NAME connection show 2>/dev/null | grep -E '^(wireguard|vpn):' | head -n1 || true)"
      VPN_NAME=""
      VPN_AVAILABLE="false"
      VPN_STATE="none"
      if [ -n "$line" ]; then
        VPN_NAME="$(printf '%s' "$line" | cut -d: -f2- | sed 's/\\:/:/g; s/\\\\/\\/g')"
        VPN_AVAILABLE="true"
      elif nmcli -t -f NAME connection show 2>/dev/null | grep -Fxq "proton"; then
        VPN_NAME="proton"
        VPN_AVAILABLE="true"
      fi

      if [ "$VPN_AVAILABLE" = "true" ]; then
        if nmcli -t -f NAME connection show --active 2>/dev/null | sed 's/\\:/:/g; s/\\\\/\\/g' | grep -Fxq "$VPN_NAME"; then
          VPN_STATE="connected"
        else
          VPN_STATE="disconnected"
        fi
      fi
    }

    detect_dns() {
      local con="$1"
      if [ -z "$con" ]; then
        printf 'DHCP'
        return
      fi
      local dns_setting ignore_auto
      dns_setting="$(nmcli -g ipv4.dns connection show "$con" 2>/dev/null || true)"
      ignore_auto="$(nmcli -g ipv4.ignore-auto-dns connection show "$con" 2>/dev/null || true)"

      if [ "$ignore_auto" != "yes" ] || [ -z "$dns_setting" ]; then
        printf 'DHCP'
      elif printf '%s' "$dns_setting" | grep -q "1.1.1.1"; then
        printf 'Cloudflare'
      elif printf '%s' "$dns_setting" | grep -q "8.8.8.8"; then
        printf 'Google'
      else
        printf 'Personalizado'
      fi
    }

    kill_tree() {
      local sig="$1"
      local parent="$2"
      local children child
      kill -STOP "$parent" 2>/dev/null || true
      children="$(pgrep -P "$parent" 2>/dev/null || true)"
      for child in $children; do
        kill_tree "$sig" "$child"
      done
      kill "-$sig" "$parent" 2>/dev/null || true
      kill -CONT "$parent" 2>/dev/null || true
    }

    stop_speedtest() {
      if [ -f "$pid_file" ]; then
        local old_pid
        old_pid="$(cat "$pid_file" 2>/dev/null || true)"
        rm -f "$pid_file"
        if [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
          kill_tree TERM "$old_pid"
          sleep 0.15
          kill_tree KILL "$old_pid"
        fi
      fi
    }

    escape_qr() {
      printf '%s' "$1" | sed 's/\\/\\\\/g; s/;/\\;/g; s/,/\\,/g; s/:/\\:/g; s/"/\\"/g'
    }

    cmd="''${1:-status}"
    shift || true

    case "$cmd" in
      status)
        get_active_conn
        get_vpn_conn
        ssid=""
        if [ "$ACTIVE_TYPE" = "wifi" ] && [ -n "$ACTIVE_NAME" ]; then
          ssid="$(nmcli -g 802-11-wireless.ssid connection show "$ACTIVE_NAME" 2>/dev/null || true)"
          [ -z "$ssid" ] && ssid="$ACTIVE_NAME"
        fi
        dns="$(detect_dns "$ACTIVE_NAME")"
        printf 'connection=%s\n' "$ACTIVE_NAME"
        printf 'iface=%s\n' "$ACTIVE_IFACE"
        printf 'type=%s\n' "$ACTIVE_TYPE"
        printf 'ssid=%s\n' "$ssid"
        printf 'dns=%s\n' "$dns"
        printf 'vpn_available=%s\n' "$VPN_AVAILABLE"
        printf 'vpn_name=%s\n' "$VPN_NAME"
        printf 'vpn_state=%s\n' "$VPN_STATE"
        ;;

      dns-set)
        provider="''${1:-}"
        get_active_conn
        if [ -z "$ACTIVE_NAME" ]; then
          echo "Nenhuma conexão ativa encontrada" >&2
          exit 1
        fi
        case "$provider" in
          DHCP)
            nmcli connection modify "$ACTIVE_NAME" ipv4.ignore-auto-dns no ipv4.dns ""
            nmcli connection modify "$ACTIVE_NAME" ipv6.ignore-auto-dns no ipv6.dns "" 2>/dev/null || true
            ;;
          Cloudflare)
            nmcli connection modify "$ACTIVE_NAME" ipv4.ignore-auto-dns yes ipv4.dns "1.1.1.1 1.0.0.1"
            nmcli connection modify "$ACTIVE_NAME" ipv6.ignore-auto-dns yes ipv6.dns "2606:4700:4700::1111 2606:4700:4700::1001" 2>/dev/null || true
            ;;
          Google)
            nmcli connection modify "$ACTIVE_NAME" ipv4.ignore-auto-dns yes ipv4.dns "8.8.8.8 8.8.4.4"
            nmcli connection modify "$ACTIVE_NAME" ipv6.ignore-auto-dns yes ipv6.dns "2001:4860:4860::8888 2001:4860:4860::8844" 2>/dev/null || true
            ;;
          *)
            echo "Provedor DNS inválido: $provider (use DHCP, Cloudflare ou Google)" >&2
            exit 1
            ;;
        esac
        nmcli connection up "$ACTIVE_NAME" >/dev/null
        printf '%s\n' "$provider"
        ;;

      vpn-toggle)
        action="''${1:-toggle}"
        get_vpn_conn
        if [ "$VPN_AVAILABLE" != "true" ] || [ -z "$VPN_NAME" ]; then
          echo "Nenhuma conexão VPN configurada no NetworkManager" >&2
          exit 1
        fi

        target="$action"
        if [ "$target" = "toggle" ]; then
          if [ "$VPN_STATE" = "connected" ]; then
            target="down"
          else
            target="up"
          fi
        fi

        if [ "$target" = "up" ]; then
          nmcli connection up "$VPN_NAME" >/dev/null
          printf 'connected\n'
        else
          nmcli connection down "$VPN_NAME" >/dev/null
          printf 'disconnected\n'
        fi
        ;;

      wifi-qr)
        ensure_runtime_dir
        rm -f "$runtime_dir"/wifi-qr-*.png

        wifi_line="$(nmcli -t -f TYPE,DEVICE,NAME connection show --active 2>/dev/null | grep -E '^(802-11-wireless|wifi):' | head -n1 || true)"
        if [ -z "$wifi_line" ]; then
          echo "Conecte-se a uma rede Wi-Fi para gerar o QR Code" >&2
          exit 1
        fi

        wifi_con="$(printf '%s' "$wifi_line" | cut -d: -f3- | sed 's/\\:/:/g; s/\\\\/\\/g')"
        ssid="$(nmcli -g 802-11-wireless.ssid connection show "$wifi_con" 2>/dev/null || true)"
        [ -z "$ssid" ] && ssid="$wifi_con"

        key_mgmt="$(nmcli -g 802-11-wireless-security.key-mgmt connection show "$wifi_con" 2>/dev/null || true)"
        sec_type="WPA"
        password=""

        if [ -z "$key_mgmt" ]; then
          sec_type="nopass"
        elif [ "$key_mgmt" = "none" ]; then
          password="$(nmcli -s -g 802-11-wireless-security.wep-key0 connection show "$wifi_con" 2>/dev/null || true)"
          if [ -n "$password" ]; then
            sec_type="WEP"
          else
            sec_type="nopass"
          fi
        else
          sec_type="WPA"
          password="$(nmcli -s -g 802-11-wireless-security.psk connection show "$wifi_con" 2>/dev/null || true)"
        fi

        esc_ssid="$(escape_qr "$ssid")"
        if [ "$sec_type" = "nopass" ] || [ -z "$password" ]; then
          qr_data="WIFI:T:nopass;S:$esc_ssid;;"
        else
          esc_pass="$(escape_qr "$password")"
          qr_data="WIFI:T:$sec_type;S:$esc_ssid;P:$esc_pass;;"
        fi

        out_file="$runtime_dir/wifi-qr-$$-$(date +%s%N).png"
        qrencode -s 8 -m 2 -t PNG -o "$out_file" "$qr_data"
        chmod 600 "$out_file"

        printf 'path=%s\n' "$out_file"
        printf 'ssid=%s\n' "$ssid"
        printf 'security=%s\n' "$sec_type"
        printf 'password=%s\n' "$password"
        ;;

      qr-clear)
        rm -f "$runtime_dir"/wifi-qr-*.png 2>/dev/null || true
        ;;

      speedtest-stop)
        stop_speedtest
        ;;

      speedtest-run)
        ensure_runtime_dir
        stop_speedtest

        iface="$(ip route show default 2>/dev/null | awk 'NR==1 { for (i = 1; i <= NF; i++) if ($i == "dev") { print $(i + 1); exit } }')"
        if [ -z "$iface" ] || [ ! -r "/sys/class/net/$iface/statistics/rx_bytes" ]; then
          printf 'error\tNenhuma interface de rede ativa\n'
          exit 1
        fi

        printf '%s\n' "$$" > "$pid_file"

        worker_pids=()
        stop_workers() {
          for pid in "''${worker_pids[@]}"; do
            kill_tree KILL "$pid"
          done
          worker_pids=()
        }

        cleanup() {
          stop_workers
          local child
          for child in $(pgrep -P "$$" 2>/dev/null || true); do
            kill_tree KILL "$child"
          done
          if [ -f "$pid_file" ] && [ "$(cat "$pid_file" 2>/dev/null || true)" = "$$" ]; then
            rm -f "$pid_file"
          fi
        }
        trap cleanup INT TERM HUP EXIT

        run_phase() {
          local mode="$1"
          local stat_file="$2"
          local prog_base="$3"
          local ticks=20
          local i t0 b0 t1 b1 dt db t_warm b_warm mbps prog avg

          printf 'phase\t%s\n' "$mode"

          for _ in 1 2 3; do
            if [ "$mode" = "down" ]; then
              (
                while true; do
                  curl -s --max-time 6 -H "User-Agent: Mozilla/5.0" -H "Referer: https://speed.cloudflare.com/" \
                    "https://speed.cloudflare.com/__down?bytes=50000000" >/dev/null 2>&1 || sleep 0.2
                done
              ) &
            else
              (
                while true; do
                  head -c 10000000 /dev/zero | curl -s --max-time 6 -H "User-Agent: Mozilla/5.0" -H "Referer: https://speed.cloudflare.com/" \
                    -X POST --data-binary @- "https://speed.cloudflare.com/__up" >/dev/null 2>&1 || sleep 0.2
                done
              ) &
            fi
            worker_pids+=($!)
          done

          t0="$(date +%s%N)"
          b0="$(cat "$stat_file" 2>/dev/null || echo 0)"
          t_warm="$t0"
          b_warm="$b0"

          for i in $(seq 1 "$ticks"); do
            sleep 0.25
            t1="$(date +%s%N)"
            b1="$(cat "$stat_file" 2>/dev/null || echo 0)"
            dt=$(( t1 - t0 ))
            db=$(( b1 - b0 ))
            t0="$t1"
            b0="$b1"
            if [ "$i" -eq 2 ]; then
              t_warm="$t1"
              b_warm="$b1"
            fi
            if [ "$dt" -gt 0 ] && [ "$db" -ge 0 ]; then
              mbps="$(awk -v db="$db" -v dt="$dt" 'BEGIN { printf "%.1f", (db * 8000.0) / dt }')"
            else
              mbps="0.0"
            fi
            prog="$(awk -v base="$prog_base" -v idx="$i" -v total="$ticks" 'BEGIN { printf "%.3f", base + (idx / total) * 0.5 }')"
            printf '%s\t%s\t%s\n' "$mode" "$mbps" "$prog"
          done

          stop_workers

          local total_dt total_db
          total_dt=$(( t0 - t_warm ))
          total_db=$(( b0 - b_warm ))
          if [ "$total_dt" -gt 0 ] && [ "$total_db" -ge 0 ]; then
            avg="$(awk -v db="$total_db" -v dt="$total_dt" 'BEGIN { printf "%.1f", (db * 8000.0) / dt }')"
          else
            avg="0.0"
          fi

          if [ "$mode" = "down" ]; then
            FINAL_DOWN="$avg"
          else
            FINAL_UP="$avg"
          fi
        }

        FINAL_DOWN="0.0"
        FINAL_UP="0.0"
        run_phase "down" "/sys/class/net/$iface/statistics/rx_bytes" "0.0"
        sleep 0.3
        run_phase "up" "/sys/class/net/$iface/statistics/tx_bytes" "0.5"
        printf 'done\t%s\t%s\n' "$FINAL_DOWN" "$FINAL_UP"
        ;;

      *)
        echo "Uso: noctalia-network-tools <status|dns-set|vpn-toggle|wifi-qr|qr-clear|speedtest-run|speedtest-stop>" >&2
        exit 1
        ;;
    esac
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

  lockscreenMonitors = config.my.desktop.monitors;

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
    razerHeadsetIconSync = lib.mkEnableOption "Sync Noctalia volume widget icon when switching to/from a Razer USB headset";
  };

  config = lib.mkIf cfg.enable {
    # Noctalia Shell v5 (serviço systemd do usuário integrado ao graphical-session.target)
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
          enabled = [
            "noctalia/bitwarden"
            "luan/network-tools"
          ];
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
          enable_scheduled_brightness = cfg.isLaptop;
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
            builtin_ids = [ "btop" "gtk3" "gtk4" "luciole" "qt" ]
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
              idleCfg = config.my.desktop.idle;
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
              actions = {
                right = "panel-toggle luan/network-tools:panel";
              };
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
      noctaliaNetworkTools
      pkgs.bitwarden-cli
      pkgs.wtype
    ] ++ lib.optionals cfg.razerHeadsetIconSync [
      noctaliaVolumeIconSync
    ];

    xdg.dataFile."noctalia/plugins/network-tools".source = ./plugins/network-tools;

    systemd.user.services.noctalia-volume-icon-sync = lib.mkIf cfg.razerHeadsetIconSync {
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
