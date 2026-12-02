{ config, lib, pkgs, ... }:

let
  chromiumWaylandVulkanArgs = lib.concatStringsSep " " [
    "--ozone-platform-hint=auto"
    "--enable-wayland-ime=true"
    "--use-gl=angle"
    "--use-angle=vulkan"
    "--disable-vulkan-surface"
    "--disable-gl-extensions=EGL_EXT_image_dma_buf_import,EGL_EXT_image_dma_buf_import_modifiers"
    "--disable-gpu-memory-buffer-compositor-resources"
    "--disable-gpu-memory-buffer-video-frames"
    "--enable-features=Vulkan,DefaultANGLEVulkan,VulkanFromANGLE,WaylandWindowDecorations,WebRTCPipeWireCapturer"
  ];
  ladybird = pkgs.callPackage ../../pkgs/ladybird.nix { };

  defaultConfigDir =
    if config.my.system.tracker.enable
    then config.my.system.tracker.configDir
    else "/home/luan/Configuration/nixos";

  updateLadybird = pkgs.writeShellApplication {
    name = "update-ladybird";
    runtimeInputs = with pkgs; [
      coreutils
      curl
      gnused
      jq
      nix
    ];
    text = ''
      MANIFEST_URL="https://download.ladybird.org/releases.json"
      TARGET_FILE="''${LADYBIRD_NIX_FILE:-${defaultConfigDir}/pkgs/ladybird.nix}"
      CHECK_ONLY=0

      while [ "$#" -gt 0 ]; do
        case "$1" in
          --check)
            CHECK_ONLY=1
            shift
            ;;
          --file)
            if [ "$#" -lt 2 ]; then
              echo "[ladybird-update] Erro: --file requer um caminho." >&2
              exit 1
            fi
            TARGET_FILE="$2"
            shift 2
            ;;
          --help|-h)
            echo "Uso: update-ladybird [--check] [--file <caminho/para/pkgs/ladybird.nix>]"
            exit 0
            ;;
          *)
            echo "[ladybird-update] Opção desconhecida: $1" >&2
            exit 1
            ;;
        esac
      done

      if [ ! -f "$TARGET_FILE" ]; then
        echo "[ladybird-update] Arquivo não encontrado: $TARGET_FILE" >&2
        exit 1
      fi

      current_version=$(sed -nE 's/^[[:space:]]*version[[:space:]]*=[[:space:]]*"([^"]+)";/\1/p' "$TARGET_FILE" | head -n1)
      current_hash=$(sed -nE 's/^[[:space:]]*hash[[:space:]]*=[[:space:]]*"([^"]+)";/\1/p' "$TARGET_FILE" | head -n1)

      if [ -z "$current_version" ] || [ -z "$current_hash" ]; then
        echo "[ladybird-update] Não foi possível ler version/hash em $TARGET_FILE" >&2
        exit 1
      fi

      manifest=$(curl --connect-timeout 5 --max-time 15 -fsSL "$MANIFEST_URL")

      IFS=$'\t' read -r latest_version latest_sha256 latest_url < <(
        printf '%s\n' "$manifest" | jq -er '
          first(
            .releases[]
            | . as $rel
            | .downloads[]
            | select(.platform == "Linux" and .architecture == "x86_64" and (.name | endswith(".AppImage")))
            | [$rel.version, .sha256, .url]
          ) | @tsv
        '
      )

      if ! [[ "$latest_version" =~ ^[0-9]+(\.[0-9]+)+([+-][0-9A-Za-z.-]+)?$ ]]; then
        echo "[ladybird-update] Versão inesperada no manifesto: $latest_version" >&2
        exit 1
      fi

      if ! [[ "$latest_sha256" =~ ^[0-9a-fA-F]{64}$ ]]; then
        echo "[ladybird-update] SHA-256 inválido no manifesto: $latest_sha256" >&2
        exit 1
      fi

      expected_url="https://download.ladybird.org/linux/''${latest_version}/ladybird-''${latest_version}-Linux-x86_64.AppImage"
      if [ "$latest_url" != "$expected_url" ]; then
        echo "[ladybird-update] URL inesperada no manifesto: $latest_url (esperado: $expected_url)" >&2
        exit 1
      fi

      latest_sri=$(nix hash convert --hash-algo sha256 --to sri "$latest_sha256")

      if [ "$current_version" = "$latest_version" ] && [ "$current_hash" = "$latest_sri" ]; then
        echo "[ladybird-update] Já está na versão mais recente ($current_version)."
        exit 0
      fi

      if [ "$CHECK_ONLY" -eq 1 ]; then
        echo "[ladybird-update] Nova versão disponível: $current_version -> $latest_version"
        exit 0
      fi

      target_dir=$(dirname "$TARGET_FILE")
      owner=$(stat -c '%u' "$TARGET_FILE")
      group=$(stat -c '%g' "$TARGET_FILE")

      tmp_file=$(mktemp "$target_dir/.ladybird.nix.XXXXXX")
      trap 'rm -f "$tmp_file"' EXIT

      sed -E \
        -e "s|^([[:space:]]*version[[:space:]]*=[[:space:]]*\")[^\"]+(\";)|\1''${latest_version}\2|" \
        -e "s|^([[:space:]]*hash[[:space:]]*=[[:space:]]*\")[^\"]+(\";)|\1''${latest_sri}\2|" \
        "$TARGET_FILE" > "$tmp_file"

      new_version=$(sed -nE 's/^[[:space:]]*version[[:space:]]*=[[:space:]]*"([^"]+)";/\1/p' "$tmp_file" | head -n1)
      new_hash=$(sed -nE 's/^[[:space:]]*hash[[:space:]]*=[[:space:]]*"([^"]+)";/\1/p' "$tmp_file" | head -n1)

      if [ "$new_version" != "$latest_version" ] || [ "$new_hash" != "$latest_sri" ]; then
        echo "[ladybird-update] Falha ao atualizar version/hash em $TARGET_FILE" >&2
        exit 1
      fi

      chmod --reference="$TARGET_FILE" "$tmp_file"
      chown "$owner:$group" "$tmp_file" 2>/dev/null || true
      mv "$tmp_file" "$TARGET_FILE"
      trap - EXIT

      echo "[ladybird-update] Atualizado: $current_version -> $latest_version ($TARGET_FILE)"
    '';
  };

  nixosRebuildWithLadybirdUpdate = lib.hiPrio (pkgs.writeShellApplication {
    name = "nixos-rebuild";
    text = ''
      should_update=0
      offline=0
      flake_ref=""

      args=("$@")
      i=0
      while [ "$i" -lt "''${#args[@]}" ]; do
        arg="''${args[$i]}"
        case "$arg" in
          switch|boot|test|build|dry-build|dry-activate)
            should_update=1
            ;;
          --offline)
            offline=1
            ;;
          --flake)
            i=$((i + 1))
            if [ "$i" -lt "''${#args[@]}" ]; then
              flake_ref="''${args[$i]}"
            fi
            ;;
          --flake=*)
            flake_ref="''${arg#--flake=}"
            ;;
        esac
        i=$((i + 1))
      done

      if [ "$should_update" -eq 1 ] && [ "$offline" -eq 0 ] && [ "''${SKIP_LADYBIRD_UPDATE:-0}" != "1" ]; then
        target_file="${defaultConfigDir}/pkgs/ladybird.nix"
        if [ -n "$flake_ref" ]; then
          flake_dir="''${flake_ref%%#*}"
          flake_dir="''${flake_dir#path:}"
          if [ -f "$flake_dir/pkgs/ladybird.nix" ]; then
            target_file="$flake_dir/pkgs/ladybird.nix"
          fi
        fi

        if [ -f "$target_file" ]; then
          ${updateLadybird}/bin/update-ladybird --file "$target_file" \
            || echo "[ladybird-update] Aviso: falha ao atualizar Ladybird; prosseguindo com o rebuild." >&2
        fi
      fi

      exec ${config.system.build.nixos-rebuild}/bin/nixos-rebuild "$@"
    '';
  });
in
{
  options.my.apps.browsers.enable = lib.mkEnableOption "Web browsers (Firefox, Chromium, and Ladybird)";

  config = lib.mkIf config.my.apps.browsers.enable {
    programs.firefox.enable = true;

    environment.systemPackages = [
      (pkgs.chromium.override {
        commandLineArgs = chromiumWaylandVulkanArgs;
      })
      ladybird
      updateLadybird
      nixosRebuildWithLadybirdUpdate
    ];

    nixpkgs.config.chromium = {
      enableWideVine = true;
    };
  };
}
