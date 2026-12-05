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
    enable = lib.mkEnableOption "Experimental Noctalia stack (Noctalia Shell, Noctalia Greeter, and Luciole file manager)";
    umbriel.enable = lib.mkEnableOption "Experimental Umbriel Wayland compositor alongside Noctalia (keeps Hyprland available as fallback session)";
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      # Noctalia Shell (pacote + xdg.sounds + serviços recomendados; serviço systemd gerenciado pelo Home Manager)
      programs.noctalia = {
        enable = true;
        recommendedServices.enable = true;
        systemd.enable = false;
      };

      # Noctalia Greeter substitui o greeter Quickshell no greetd
      my.system.greetd.backend = lib.mkForce "noctalia";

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

      # Registra o Luciole como FileChooser no xdg-desktop-portal preservando o backend do Hyprland
      xdg.portal = {
        extraPortals = [
          luciolePkg
        ];
        config.hyprland = {
          default = [ "hyprland" "gtk" ];
          "org.freedesktop.impl.portal.FileChooser" = [ "luciole" "gtk" ];
        };
      };

      # Propaga o modo experimental automaticamente para o Home Manager
      home-manager.users.luan.my.experimental.noctalia = {
        enable = true;
        isLaptop = lib.mkDefault config.my.roles.laptop.enable;
      };
    }

    (lib.mkIf cfg.umbriel.enable {
      # Umbriel (compositor Wayland oficial do ecossistema Noctalia + xdg-desktop-portal-umbriel)
      # O xdg-desktop-portal-umbriel já inclui FileChooser=luciole;gtk no umbriel-portals.conf.
      programs.umbriel.enable = true;

      # Pré-seleciona Umbriel no Noctalia Greeter mantendo Hyprland disponível na lista de sessões
      my.system.greetd.defaultSession = lib.mkForce "Umbriel";

      # Propaga a configuração do Umbriel para o Home Manager
      home-manager.users.luan.my.experimental.noctalia.umbriel.enable = true;
    })
  ]);
}
