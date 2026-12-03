{ config, lib, pkgs, ... }:

{
  options.my.apps.waydroid.enable = lib.mkEnableOption "Waydroid Android container support";

  config = lib.mkIf config.my.apps.waydroid.enable {
    virtualisation.waydroid = {
      enable = true;
      # Kernels 6.17+ omitem ip_tables legado (CONFIG_NETFILTER_XTABLES_LEGACY),
      # então o waydroid-net.sh precisa usar nftables.
      package = pkgs.waydroid-nftables;
    };

    # Ferramentas auxiliares (ADB e dependências do waydroid_script)
    environment.systemPackages = with pkgs; [
      android-tools
      curl
      git
      jq
      lzip
      python3
    ];
  };
}
