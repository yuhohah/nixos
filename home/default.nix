{ ... }:
{
  imports = [
    ./common.nix
    ./desktop.nix

    # Desktop Environment (Noctalia + Umbriel)
    ./noctalia/default.nix
    ./umbriel/default.nix

    # Apps
    ./alacritty/default.nix
    ./satty/config.nix
    ./fastfetch/default.nix
  ];
}
