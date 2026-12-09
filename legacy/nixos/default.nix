{ config, lib, pkgs, ... }:

let
  cfg = config.my.legacy.desktop;
  noctaliaEnabled = config.my.experimental.noctalia.enable or false;
in
{
  imports = [
    ./hyprland.nix
    ./greetd-quickshell.nix
  ];

  options.my.legacy.desktop.enable = lib.mkEnableOption
    "Isolated legacy desktop stack (Hyprland, Quickshell, Mako, Vicinae, Hyprlock, Hypridle, awww wallpaper)";

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      my.system.hyprland.enable = true;

      environment.systemPackages = with pkgs; [
        awww
        hypridle
        nautilus
        nautilus-python
      ];

      security.pam.services.hyprlock = { };

      home-manager.users.luan = {
        imports = [ ../home ];
      };
    }

    (lib.mkIf (!noctaliaEnabled) {
      my.legacy.greetdQuickshell.enable = lib.mkDefault config.my.system.greetd.enable;
    })

    (lib.mkIf noctaliaEnabled {
      xdg.portal.config.hyprland = {
        default = [ "hyprland" "gtk" ];
        "org.freedesktop.impl.portal.FileChooser" = [ "luciole" "gtk" ];
      };
    })
  ]);
}
