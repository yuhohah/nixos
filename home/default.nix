{ ... }:
{
  imports = [
    ./common.nix

    # Desktop Environment (Hyprland)
    ./hyprland/default.nix
    ./hyprland/hypridle.nix
    ./hyprland/hyprlock.nix
    ./quickshell/default.nix
    ./noctalia/default.nix
    ./umbriel/default.nix
    ./mako/default.nix

    # Apps
    ./alacritty/default.nix
    ./satty/config.nix
    ./fastfetch/default.nix
    ./vicinae/default.nix
  ];
}
