{ pkgs, lib, ... }:

let
  t3Pkg = pkgs.callPackage ./package.nix { };

  t3Runner = pkgs.writeShellScript "t3code-start" ''
    export SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
    export NIX_SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
    export SSL_CERT_DIR=/etc/ssl/certs
    export REQUESTS_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt
    export T3CODE_TELEMETRY_ENABLED=false
    export T3CODE_OTEL_SDK_DISABLED=true
    exec ${t3Pkg}/bin/t3 serve --host 127.0.0.1 --port 3773
  '';
in
{
  home.packages = [ t3Pkg ];

  # Systemd user service running T3 Code as a background server
  systemd.user.services.t3code = {
    Unit = {
      Description = "T3 Code Web Server";
      After = [ "network.target" ];
    };

    Service = {
      Type = "simple";
      Environment = [
        "NODE_ENV=production"
        "PATH=/run/current-system/sw/bin:${lib.makeBinPath [ pkgs.nodejs_24 pkgs.coreutils pkgs.git pkgs.openssh pkgs.curl pkgs.opencode pkgs.python3 ]}:%h/.local/bin:%h/.npm-global/bin"
        "SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt"
        "NIX_SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt"
        "SSL_CERT_DIR=/etc/ssl/certs"
        "REQUESTS_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt"
        "T3CODE_TELEMETRY_ENABLED=false"
        "T3CODE_OTEL_SDK_DISABLED=true"
      ];
      WorkingDirectory = "%h";
      ExecStart = "${t3Runner}";
      KillMode = "mixed";
      Restart = "always";
      RestartSec = 5;
    };

    Install = {
      WantedBy = [ "default.target" ];
    };
  };
}
