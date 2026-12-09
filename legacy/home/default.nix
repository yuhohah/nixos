{ config, lib, hostName ? null, ... }:

let
  desktop = config.my.desktop;
  noctaliaEnabled = config.my.experimental.noctalia.enable or false;
  hostQuickshellConfig =
    if hostName != null && builtins.pathExists ./quickshell/hosts/${hostName}/shell.json
    then ./quickshell/hosts/${hostName}/shell.json
    else ./quickshell/hosts/shield/shell.json;
in
{
  imports = [
    ./hyprland/default.nix
    ./hyprland/hypridle.nix
    ./hyprland/hyprlock.nix
    ./quickshell/default.nix
    ./mako/default.nix
    ./vicinae/default.nix
    ./scripts/wallpaper.nix
  ];

  # Herda a configuração compartilhada de desktop (monitores, teclado, workspaces, autostart, idle)
  my.hyprland = {
    desktopShell = lib.mkDefault (if noctaliaEnabled then "noctalia" else "quickshell");
    keyboard = {
      layout = lib.mkDefault desktop.keyboard.layout;
      variant = lib.mkDefault desktop.keyboard.variant;
    };
    autostart = desktop.autostart;
    monitors = lib.mkDefault desktop.monitors;
    workspaces = lib.mkDefault desktop.workspaces;
  };

  my.hypridle = {
    screensaverTimeout = lib.mkDefault desktop.idle.screensaverTimeout;
    lockTimeout = lib.mkDefault desktop.idle.lockTimeout;
    dpmsTimeout = lib.mkDefault desktop.idle.dpmsTimeout;
    suspendTimeout = lib.mkDefault desktop.idle.suspendTimeout;
    dimOnIdle = lib.mkDefault desktop.idle.dimOnIdle;
    dimLevel = lib.mkDefault desktop.idle.dimLevel;
    resumeBrightness = lib.mkDefault desktop.idle.resumeBrightness;
  };

  my.quickshell = {
    enable = lib.mkDefault (!noctaliaEnabled);
    configFile = lib.mkDefault hostQuickshellConfig;
  };

  services.mako.enable = lib.mkDefault (!noctaliaEnabled);
  programs.vicinae.enable = lib.mkDefault (!noctaliaEnabled);
  programs.hyprlock.enable = lib.mkDefault (!noctaliaEnabled);
  services.hypridle.enable = lib.mkDefault (!noctaliaEnabled);

  wallpaper = {
    enable = lib.mkDefault (!noctaliaEnabled);
    dir = ../../images/wallpaper;
  };
}
