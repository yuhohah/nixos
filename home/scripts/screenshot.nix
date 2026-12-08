{ pkgs, ... }:

let
  screenshotScript = pkgs.writeShellScriptBin "screenshot" ''
    XDG_PICTURES_DIR="$HOME/Pictures/Screenshots"
    OUTPUT_DIR="''${XDG_PICTURES_DIR:-$HOME/Pictures}"

    if [[ ! -d "$OUTPUT_DIR" ]]; then
      ${pkgs.libnotify}/bin/notify-send "Screenshot directory does not exist: $OUTPUT_DIR" -u critical -t 3000
      exit 1
    fi

    pkill slurp && exit 0

    MODE="''${1:-smart}"
    PROCESSING="''${2:-slurp}"

    is_umbriel() {
      [[ -n "''${UMBRIEL_SOCKET:-}" || "''${XDG_CURRENT_DESKTOP:-}" == "umbriel" ]]
    }

    get_rectangles() {
      if is_umbriel && command -v umbriel >/dev/null 2>&1; then
        umbriel windows --json | ${pkgs.jq}/bin/jq -r '.[] | select(.visible == true and (.minimized | not) and .w > 0 and .h > 0) | "\(.x),\(.y) \(.w)x\(.h)"'
        umbriel outputs --json | ${pkgs.jq}/bin/jq -r '.[] | select(.enabled == true) | "\(.position.x),\(.position.y) \(.logical_size.width)x\(.logical_size.height)"'
      else
        local active_workspace=$(${pkgs.hyprland}/bin/hyprctl monitors -j | ${pkgs.jq}/bin/jq -r '.[] | select(.focused == true) | .activeWorkspace.id')
        ${pkgs.hyprland}/bin/hyprctl clients -j | ${pkgs.jq}/bin/jq -r --arg ws "$active_workspace" '.[] | select(.workspace.id == ($ws | tonumber)) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"'
        ${pkgs.hyprland}/bin/hyprctl monitors -j | ${pkgs.jq}/bin/jq -r --arg ws "$active_workspace" '.[] | select(.activeWorkspace.id == ($ws | tonumber)) | "\(.x),\(.y) \((.width / .scale) | floor)x\((.height / .scale) | floor)"'
      fi
    }

    case "$MODE" in
      region)
        ${pkgs.wayfreeze}/bin/wayfreeze & PID=$!
        sleep .1
        SELECTION=$(${pkgs.slurp}/bin/slurp 2>/dev/null)
        kill $PID 2>/dev/null
        ;;
      windows)
        ${pkgs.wayfreeze}/bin/wayfreeze & PID=$!
        sleep .1
        SELECTION=$(get_rectangles | ${pkgs.slurp}/bin/slurp -r 2>/dev/null)
        kill $PID 2>/dev/null
        ;;
      fullscreen)
        if is_umbriel && command -v umbriel >/dev/null 2>&1; then
          SELECTION=$(umbriel outputs --json | ${pkgs.jq}/bin/jq -r '.[] | select(.focused == true) | "\(.position.x),\(.position.y) \(.logical_size.width)x\(.logical_size.height)"')
        else
          SELECTION=$(${pkgs.hyprland}/bin/hyprctl monitors -j | ${pkgs.jq}/bin/jq -r '.[] | select(.focused == true) | "\(.x),\(.y) \((.width / .scale) | floor)x\((.height / .scale) | floor)"')
        fi
        ;;
      smart|*)
        RECTS=$(get_rectangles)
        ${pkgs.wayfreeze}/bin/wayfreeze & PID=$!
        sleep .1
        SELECTION=$(echo "$RECTS" | ${pkgs.slurp}/bin/slurp 2>/dev/null)
        kill $PID 2>/dev/null

        if [[ "$SELECTION" =~ ^([0-9]+),([0-9]+)[[:space:]]([0-9]+)x([0-9]+)$ ]]; then
          if (( ''${BASH_REMATCH[3]} * ''${BASH_REMATCH[4]} < 20 )); then
            click_x="''${BASH_REMATCH[1]}"
            click_y="''${BASH_REMATCH[2]}"

            while IFS= read -r rect; do
              if [[ "$rect" =~ ^([0-9]+),([0-9]+)[[:space:]]([0-9]+)x([0-9]+) ]]; then
                rect_x="''${BASH_REMATCH[1]}"
                rect_y="''${BASH_REMATCH[2]}"
                rect_width="''${BASH_REMATCH[3]}"
                rect_height="''${BASH_REMATCH[4]}"

                if (( click_x >= rect_x && click_x < rect_x+rect_width && click_y >= rect_y && click_y < rect_y+rect_height )); then
                  SELECTION="''${rect_x},''${rect_y} ''${rect_width}x''${rect_height}"
                  break
                fi
              fi
            done <<< "$RECTS"
          fi
        fi
        ;;
    esac

    [ -z "$SELECTION" ] && exit 0

    if [[ $PROCESSING == "slurp" ]]; then
      ${pkgs.grim}/bin/grim -g "$SELECTION" - |
        ${pkgs.satty}/bin/satty --filename - \
          --output-filename "$OUTPUT_DIR/screenshot-$(date +'%Y-%m-%d_%H-%M-%S').png" \
          --early-exit \
          --action-on-enter save-to-clipboard \
          --save-after-copy \
          --copy-command '${pkgs.wl-clipboard}/bin/wl-copy'
    else
      ${pkgs.grim}/bin/grim -g "$SELECTION" - | ${pkgs.wl-clipboard}/bin/wl-copy
    fi
  '';
in
{
  home.packages = [ screenshotScript ];

  # Screenshots directory
  home.file."Pictures/Screenshots/.keep".text = "";
}
