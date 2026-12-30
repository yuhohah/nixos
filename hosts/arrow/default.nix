{ lib, pkgs, ... }:

{
  networking.hostName = "arrow";
  imports = [
    ./hardware-configuration.nix
    ../../modules/system/common.nix
  ];

  # Sistema base
  my.system.core.enable = true;
  my.system.networking.enable = true;
  my.system.audio.enable = true;
  my.system.greetd.enable = true;
  my.system.users.enable = true;
  my.system.gvfs.enable = true;
  my.system.tracker = {
    enable = true;
    configDir = "/home/luan/Configuration/nixos";
  };

  # Noctalia Shell + Noctalia Greeter + Luciole (Noctalia Files) + Umbriel
  # Para reativar a stack antiga (Hyprland + Quickshell), habilite my.legacy.desktop.enable = true
  my.experimental.noctalia = {
    enable = true;
    umbriel.enable = true;
  };

  # Aplicativos
  my.apps.core.enable = true;
  my.apps.browsers.enable = true;
  my.apps.dev.enable = true;
  my.apps.media.enable = true;

  # Role de hardware e usuário
  my.roles.laptop.enable = true;

  # Layout mobile + túnel SSH via Tailscale MagicDNS para o workstation desktop (shield)
  home-manager.users.luan = {
    my.desktop = {
      keyboard = {
        layout = "br,es";
        variant = "abnt2,";
      };
      monitors = [
        { output = "eDP-1"; mode = "1920x1080"; position = "0x0"; scale = "1"; }
        { output = "HDMI-A-1"; mode = "1920x1080@144"; position = "1920x0"; scale = "1"; }
      ];
      workspaces = [
        { workspace = "1"; monitor = "eDP-1"; }
      ];
    };

    programs.ssh.settings = {
      # Conexão via Tailscale MagicDNS para o workstation desktop (shield)
      "shield" = {
        HostName = "shield";
        User = "luan";
        IdentityFile = "~/.ssh/id_ed25519";
        ServerAliveInterval = 30;
        ServerAliveCountMax = 3;
      };
    };

    home.packages = [
      (pkgs.writeShellScriptBin "tunnel-shield" ''
        echo "=========================================================="
        echo " Conectando ao túnel SSH com shield (Tailscale MagicDNS)"
        echo "   - T3 Code:   http://localhost:3773"
        echo "=========================================================="
        echo ""
        if [ "''${1:-}" = "-s" ] || [ "''${1:-}" = "--shell" ]; then
          shift
          exec ssh -v -L 3773:localhost:3773 shield "$@"
        else
          echo "Pressione Ctrl+C para encerrar o túnel."
          exec ssh -v -N -L 3773:localhost:3773 shield "$@"
        fi
      '')

      (pkgs.writeShellScriptBin "tunnel-shield-shell" ''
        echo "=========================================================="
        echo " Conectando ao shell remoto com túnel SSH (shield)"
        echo "   - T3 Code:   http://localhost:3773"
        echo "=========================================================="
        echo ""
        exec ssh -v -L 3773:localhost:3773 shield "$@"
      '')
    ];

    programs.zsh.shellAliases = {
      ai-tunnel = "tunnel-shield";
      ai-tunnel-remote = "tunnel-shield";
      tunnel-shield = "tunnel-shield";
      ssh-shield = "ssh -v shield";
    };

    xdg.desktopEntries.ai-tunnel = {
      name = "AI SSH Tunnel (shield)";
      genericName = "SSH Tunnel";
      comment = "Conecta ao túnel SSH do shield (T3 Code)";
      exec = "alacritty -e tunnel-shield";
      terminal = false;
      icon = "network-vpn";
      categories = [ "Network" "Development" ];
    };
  };

  # Aceleração de vídeo (VA-API) para GPU integrada Intel
  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      intel-media-driver
      intel-vaapi-driver
      vpl-gpu-rt
    ];
  };

  # Swap desativado no arrow (mantido apenas no shield)
  swapDevices = lib.mkForce [ ];

  boot.kernelPackages = pkgs.linuxPackages_latest;
  hardware.enableRedistributableFirmware = true;
}
