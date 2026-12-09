{ lib, fetchurl, appimageTools }:

let
  pname = "longshot-launcher";
  version = "2.1.0";

  # Official release: https://git.magicbean.dev/MagicBeanDev/LongshotLauncher/releases
  src = fetchurl {
    url = "https://git.magicbean.dev/MagicBeanDev/LongshotLauncher/releases/download/v${version}/LongshotLauncher-v${version}-linux-x64.AppImage";
    hash = "sha256-28iFjOqKZmBgp3uo/yK6xZ92f7PXdUctgIj5kQDmYrY=";
  };

  appimageContents = appimageTools.extract {
    inherit pname version src;
  };
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraPkgs = pkgs: with pkgs; [
    gamescope
    gamemode
  ];

  # Managed declaratively by Nix: skip first-run AppImage self-install/self-update
  # and point any shortcuts created by Longshot at the stable system wrapper.
  profile = ''
    export LONGSHOT_LAUNCHER_NO_SELF_UPDATE=1
    if [ -x /run/current-system/sw/bin/longshot-launcher ]; then
      export LONGSHOT_LAUNCHER_EXE=/run/current-system/sw/bin/longshot-launcher
    fi
  '';

  extraInstallCommands = ''
    ln -s longshot-launcher $out/bin/LongshotLauncher

    install -Dm444 ${appimageContents}/longshot-launcher.desktop \
      $out/share/applications/longshot-launcher.desktop
    substituteInPlace $out/share/applications/longshot-launcher.desktop \
      --replace-quiet 'Exec=LongshotLauncher' 'Exec=longshot-launcher'

    install -Dm444 ${appimageContents}/longshot-launcher.png \
      $out/share/icons/hicolor/512x512/apps/longshot-launcher.png
  '';

  meta = {
    description = "Build and play Longshot from your own copy of the game (official AppImage)";
    homepage = "https://longshot.magicbean.dev";
    license = lib.licenses.gpl3Plus;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "longshot-launcher";
  };
}
