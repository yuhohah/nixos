{ config, lib, pkgs, ... }:

{
  options.my.apps.core.enable = lib.mkEnableOption "Core desktop and system utility applications";

  config = lib.mkIf config.my.apps.core.enable {
    environment.systemPackages = with pkgs; [
      # Principais Dependências do Sistema
      wget
      tree
      neovim
      pavucontrol
      btop
      bash
      ntfs3g
      exfatprogs

      # Dependências do Screenshot
      grim
      slurp
      wl-clipboard
      wayfreeze
      satty
      jq
      libnotify

      aisleriot
    ];
  };
}
