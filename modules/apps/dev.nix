{ config, lib, pkgs, ... }:

{
  options.my.apps.dev.enable = lib.mkEnableOption "Development tools, AI CLIs, Docker and Wireshark";

  config = lib.mkIf config.my.apps.dev.enable {
    environment.systemPackages = with pkgs; [
      vscode
      obsidian
      antigravity-ide
      chatgpt
      codex
      opencode
      android-studio
      notepad-next
    ];

    virtualisation.docker = {
      enable = true;
      enableOnBoot = false;
    };
    programs.nix-ld = {
      enable = true;
      # Bibliotecas X11/xkb exigidas por binários externos como cua-driver
      libraries = with pkgs; [
        libx11
        libxi
        libxkbcommon
        libxcb
        libxau
        libxdmcp
        libxext
      ];
    };
    # Barramento AT-SPI para leitura da árvore de acessibilidade (ex: cua-driver)
    services.gnome.at-spi2-core.enable = true;
    programs.wireshark.enable = true;
  };
}
