{ config, lib, pkgs, ... }:

{
  options.my.roles.laptop.enable = lib.mkEnableOption "Laptop Role (power management, mobility and mobile desktop profile)";

  config = lib.mkIf config.my.roles.laptop.enable {
    # Ferramentas e utilitários para mobilidade / laptop
    environment.systemPackages = with pkgs; [
      brightnessctl       # Controle de brilho de tela
      pamixer             # Controle de volume via CLI
      playerctl           # Controle de media players
      acpi                # Informações de bateria
      powertop            # Monitor de consumo de energia
      networkmanagerapplet # Applet de rede
      wdisplays           # Configuração de displays externos
      wlr-randr           # Gerenciamento de monitores via CLI
      wlogout             # Menu de logout / suspend / shutdown
      lm_sensors          # Sensores térmicos
      usbutils            # lsusb
      pciutils            # lspci
      inxi                # Informações do sistema
    ];

    # Serviços de energia
    services.power-profiles-daemon.enable = false;
    services.upower.enable = true;

    # TLP com três perfis. Sufixos (TLP >= 1.9):
    #   _AC  → performance   _BAT → balanced   _SAV → power-saver
    # Parâmetros sem variante _SAV usam o valor de _BAT no power-saver.
    services.tlp = {
      enable = true;

      # tlp-pd expõe a API D-Bus do power-profiles-daemon (tlpctl/powerprofilesctl),
      # permitindo trocar o perfil pelo Quickshell sem root (polkit: sessão ativa).
      pd.enable = true;

      settings = {
        # Perfil aplicado no boot e a cada troca de fonte de energia.
        # AUTO_SWITCH=1: a escolha manual (Quickshell) vale até plugar/desplugar
        # o carregador — evita esquecer o modo desempenho ligado na bateria.
        TLP_AUTO_SWITCH = 1;
        TLP_PROFILE_AC = "BAL";
        TLP_PROFILE_BAT = "SAV";

        # ---------- CPU ----------
        CPU_SCALING_GOVERNOR_ON_AC = "performance";
        CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
        CPU_SCALING_GOVERNOR_ON_SAV = "powersave";

        CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
        CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_performance";
        CPU_ENERGY_PERF_POLICY_ON_SAV = "power";

        CPU_MIN_PERF_ON_AC = 0;
        CPU_MAX_PERF_ON_AC = 100;
        CPU_MIN_PERF_ON_BAT = 0;
        CPU_MAX_PERF_ON_BAT = 100;
        CPU_MIN_PERF_ON_SAV = 0;
        CPU_MAX_PERF_ON_SAV = 60;

        CPU_BOOST_ON_AC = 1;
        CPU_BOOST_ON_BAT = 1;
        CPU_BOOST_ON_SAV = 0;

        CPU_HWP_DYN_BOOST_ON_AC = 1;
        CPU_HWP_DYN_BOOST_ON_BAT = 1;
        CPU_HWP_DYN_BOOST_ON_SAV = 0;

        # ACPI platform profile (ventoinhas/limites térmicos do firmware)
        PLATFORM_PROFILE_ON_AC = "performance";
        PLATFORM_PROFILE_ON_BAT = "balanced";
        PLATFORM_PROFILE_ON_SAV = "low-power";

        # ---------- Barramentos / dispositivos ----------
        PCIE_ASPM_ON_AC = "default";
        PCIE_ASPM_ON_BAT = "default";
        PCIE_ASPM_ON_SAV = "powersupersave";

        RUNTIME_PM_ON_AC = "on";
        RUNTIME_PM_ON_BAT = "auto";

        WIFI_PWR_ON_AC = "off";
        WIFI_PWR_ON_BAT = "on";

        USB_AUTOSUSPEND = 1;
        SOUND_POWER_SAVE_ON_AC = 1;
        SOUND_POWER_SAVE_ON_BAT = 1;
        NMI_WATCHDOG = 0;

        # Ao desplugar o carregador, desliga rádios ociosos (Bluetooth sem
        # dispositivo conectado). Reative pelo painel de Bluetooth se precisar.
        DEVICES_TO_DISABLE_ON_BAT_NOT_IN_USE = [ "bluetooth" "nfc" "wwan" ];
      };
    };

    # Daemons de hardware e automação
    services.acpid.enable = true;
    services.udisks2.enable = true;
    services.blueman.enable = true;

    hardware.bluetooth = {
      enable = true;
      powerOnBoot = true;
      settings = {
        General = {
          Experimental = true;
          FastConnectable = true;
          JustWorksRepairing = "always";
          Privacy = "device";
        };
        Policy = {
          AutoEnable = true;
        };
      };
    };

    # Poupa CPU/bateria desativando perfil de baixa latência do PipeWire por padrão
    my.system.audio.lowLatency.enable = lib.mkDefault false;

    # Injeção de perfil no Home Manager
    home-manager.users.luan = {
      imports = [
        ../../home/scripts/battery-alert.nix
      ];

      my.hypridle = {
        screensaverTimeout = lib.mkDefault 150;
        lockTimeout = lib.mkDefault 480;
        suspendTimeout = lib.mkDefault 900;
        dimOnIdle = lib.mkDefault true;
      };
    };
  };
}
