{ config, lib, pkgs, ... }:

{
  options.my.apps.dev.enable = lib.mkEnableOption "Development tools, AI CLIs, Docker and Wireshark";

  config = lib.mkIf config.my.apps.dev.enable {
    environment.systemPackages = with pkgs; [
      vscode
      obsidian
      antigravity-ide
      codex
      opencode
      android-studio
      notepad-next
    ];

    virtualisation.docker = {
      enable = true;
      enableOnBoot = false;
    };
    programs.nix-ld.enable = true;
    programs.wireshark.enable = true;
  };
}
