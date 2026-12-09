{ config, lib, pkgs, inputs, ... }:

let
  cfg = config.my.experimental.noctalia;
  luciolePkg = inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
{
  imports = [
    inputs.luciole.nixosModules.default
  ];

  options.my.experimental.noctalia = {
    enable = lib.mkEnableOption "Noctalia desktop stack (Noctalia Shell, Noctalia Greeter, and Luciole file manager)";
    umbriel.enable = lib.mkEnableOption "Umbriel Wayland compositor alongside Noctalia";
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      # Noctalia Shell (pacote + xdg.sounds + serviços recomendados; serviço systemd gerenciado pelo Home Manager)
      programs.noctalia = {
        enable = true;
        recommendedServices.enable = true;
        systemd.enable = false;
      };

      # Luciole (Noctalia Files) + helpers opcionais de preview/thumbnails/arquivos compactados
      programs.luciole.enable = true;
      services.gvfs.enable = lib.mkDefault true;

      environment.systemPackages = with pkgs; [
        ffmpeg
        ffmpegthumbnailer
        poppler-utils
        bat
        _7zz
        bubblewrap
      ];

      # Registra o Luciole e GTK no xdg-desktop-portal
      xdg.portal.extraPortals = [
        luciolePkg
        pkgs.xdg-desktop-portal-gtk
      ];

      # Propaga a configuração do Noctalia automaticamente para o Home Manager
      home-manager.users.luan.my.experimental.noctalia = {
        enable = true;
        isLaptop = lib.mkDefault config.my.roles.laptop.enable;
      };
    }

    (lib.mkIf cfg.umbriel.enable {
      # Umbriel (compositor Wayland oficial do ecossistema Noctalia + xdg-desktop-portal-umbriel)
      # O xdg-desktop-portal-umbriel já inclui FileChooser=luciole;gtk no umbriel-portals.conf.
      programs.umbriel.enable = true;

      my.system.greetd.defaultSession = lib.mkDefault "Umbriel";

      # Propaga a configuração do Umbriel para o Home Manager
      home-manager.users.luan.my.experimental.noctalia.umbriel.enable = true;
    })
  ]);
}
