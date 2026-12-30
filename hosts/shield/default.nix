{ pkgs, ... }:

{
  networking.hostName = "shield";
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
  my.apps.waydroid.enable = true;

  # Oculta as saídas ALC887 e mantém apenas o microfone Razer.
  services.pipewire.wireplumber.extraConfig."51-audio-devices" = {
    "monitor.alsa.rules" = [
      {
        matches = [
          { "node.name" = "~alsa_output[.]pci-0000_0a_00[.]3[.].*"; }
          {
            "media.class" = "Audio/Source";
            "node.name" = "!~alsa_input[.]usb-Razer_Razer_USB_Sound_Card_.*";
          }
        ];
        actions.update-props."node.disabled" = true;
      }
    ];
  };

  # Role de jogos e usuário
  my.roles.gaming.enable = true;

  # Stack de AI e layout desktop
  home-manager.users.luan = {
    home.stateVersion = "26.11";

    imports = [
      ../../home/t3code
    ];

    my.experimental.noctalia.razerHeadsetIconSync = true;

    my.desktop = {
      keyboard = {
        layout = "us";
        variant = "intl";
      };
      monitors = [
        { output = "HDMI-A-1"; mode = "1920x1080@144"; position = "0x0"; scale = "1"; }
        { output = "HDMI-A-2"; mode = "1920x1080@74.973"; position = "1920x0"; scale = "1"; }
      ];
      workspaces = [
        { workspace = "1"; monitor = "HDMI-A-1"; }
        { workspace = "2"; monitor = "HDMI-A-2"; }
        { workspace = "3"; monitor = "HDMI-A-1"; }
        { workspace = "4"; monitor = "HDMI-A-2"; }
      ];
    };
  };

  # Versão inicial da nova instalação do shield
  system.stateVersion = "26.11";

  # Partição dedicada de jogos (exFAT, LABEL=Jogos)
  fileSystems."/mnt/Jogos" = {
    device = "/dev/disk/by-uuid/F239-B8DB";
    fsType = "exfat";
    options = [ "rw" "uid=1000" "gid=996" "umask=0022" "noatime" "nofail" "x-systemd.device-timeout=5s" "x-gvfs-show" "x-gvfs-name=Jogos" ];
  };

  # Bootloader Limine leve (UEFI) para alternar entre NixOS e Windows 11
  boot.loader = {
    timeout = 5;
    systemd-boot.enable = false;
    limine = {
      enable = true;
      efiSupport = true;
      maxGenerations = 10;
      style.wallpapers = [ ];
      extraEntries = ''
        /Windows 11
            protocol: efi
            path: guid(013c4697-1b81-4722-a4f2-0b0b6dfe958f):/EFI/Microsoft/Boot/bootmgfw.efi
      '';
    };
  };

  # Evita diferença de 3h no relógio ao alternar entre NixOS e Windows
  time.hardwareClockInLocalTime = true;

  # Swap via ZRAM apenas no shield
  zramSwap = {
    enable = true;
    memoryPercent = 50;
  };

  # Tuning de memória para ZRAM (latência zero, evita readahead de 8 páginas e stutter de kswapd)
  boot.kernel.sysctl = {
    "vm.page-cluster" = 0;
    "vm.swappiness" = 100;
    "vm.watermark_boost_factor" = 0;
    "vm.watermark_scale_factor" = 125;
  };

  # Kernel mais recente, firmware e perfil de energia/desempenho herdados do desktop anterior
  boot.kernelPackages = pkgs.linuxPackages_latest;
  hardware.enableRedistributableFirmware = true;
  hardware.bluetooth.enable = false;
  powerManagement.cpuFreqGovernor = "performance";
  services.power-profiles-daemon.enable = false;

  # SSH restrito à interface tailscale0 e autenticação somente por chave
  services.openssh = {
    enable = true;
    openFirewall = false;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowUsers = [ "luan" ];
      ClientAliveInterval = 30;
      ClientAliveCountMax = 3;
    };
  };

  # Mosh para sessões móveis resilientes (Wi-Fi <-> 4G/5G), restrito à interface tailscale0
  programs.mosh = {
    enable = true;
    openFirewall = false;
  };

  # Multiplexador de terminal para manter sessões ativas ao acessar pelo celular
  programs.tmux = {
    enable = true;
    clock24 = true;
    historyLimit = 10000;
    extraConfig = ''
      set -g mouse on
    '';
  };

  # Chaves SSH autorizadas (notebook arrow; adicione aqui a chave pública Ed25519 do celular)
  users.users.luan.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDWIovLxUNhoNHtYwSVduhurWeQkttct4dOrNALPrhNB luan@arrow"
  ];

  # Publica o T3 Code via HTTPS seguro na rede privada Tailscale (acesso direto pelo navegador de qualquer aparelho)
  systemd.services.tailscale-service-t3 = {
    description = "Publicar T3 Code via Tailscale Serve (HTTPS :443)";
    after = [ "tailscaled.service" ];
    wants = [ "tailscaled.service" ];
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = pkgs.writeShellScript "tailscale-serve-t3" ''
        if ${pkgs.tailscale}/bin/tailscale status >/dev/null 2>&1; then
          ${pkgs.util-linux}/bin/flock /run/tailscale-services.lock \
            ${pkgs.tailscale}/bin/tailscale serve \
              --bg \
              --https=443 \
              --yes \
              http://127.0.0.1:3773
        fi
      '';
    };
  };
}
