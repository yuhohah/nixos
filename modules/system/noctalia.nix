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
  };

  config = lib.mkIf cfg.enable {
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
    home-manager.users.luan.my.experimental.noctalia.enable = true;
  };
}
