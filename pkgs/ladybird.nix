{ lib, fetchurl, appimageTools }:

let
  pname = "ladybird";
  version = "2026.49.2";

  # Official release manifest: https://download.ladybird.org/releases.json
  src = fetchurl {
    url = "https://download.ladybird.org/linux/${version}/ladybird-${version}-Linux-x86_64.AppImage";
    hash = "sha256-ySF0dqsobRBZAPez2lzxjiK9Zjy0PZv6BIulSpldDcc=";
  };

  appimageContents = appimageTools.extract {
    inherit pname version src;
  };
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraInstallCommands = ''
    ln -s ladybird $out/bin/Ladybird

    install -Dm444 ${appimageContents}/usr/share/applications/org.ladybird.Ladybird.desktop \
      $out/share/applications/org.ladybird.Ladybird.desktop
    substituteInPlace $out/share/applications/org.ladybird.Ladybird.desktop \
      --replace-quiet 'Exec=Ladybird' 'Exec=ladybird'

    install -Dm444 ${appimageContents}/usr/share/icons/hicolor/scalable/apps/org.ladybird.Ladybird.svg \
      $out/share/icons/hicolor/scalable/apps/org.ladybird.Ladybird.svg
  '';

  meta = {
    description = "Truly independent web browser (official AppImage)";
    homepage = "https://ladybird.org";
    license = lib.licenses.bsd2;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "ladybird";
  };
}
