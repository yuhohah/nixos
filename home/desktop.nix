{ config, lib, ... }:

let
  cfg = config.my.desktop;
in
{
  options.my.desktop = {
    keyboard = {
      layout = lib.mkOption {
        type = lib.types.str;
        default = "us";
        description = "XKB keyboard layout(s) shared across desktop compositors and greeter.";
      };
      variant = lib.mkOption {
        type = lib.types.str;
        default = "intl";
        description = "XKB keyboard variant(s) shared across desktop compositors and greeter.";
      };
    };

    autostart = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Extra commands started on desktop session startup.";
    };

    monitors = lib.mkOption {
      type = lib.types.listOf (lib.types.submodule {
        options = {
          output = lib.mkOption { type = lib.types.str; };
          mode = lib.mkOption { type = lib.types.str; };
          position = lib.mkOption { type = lib.types.str; default = "auto"; };
          scale = lib.mkOption { type = lib.types.str; default = "1"; };
        };
      });
      default = [ ];
      description = "Declarative monitor definitions shared across compositors and lockscreen.";
    };

    workspaces = lib.mkOption {
      type = lib.types.listOf (lib.types.submodule {
        options = {
          workspace = lib.mkOption { type = lib.types.str; };
          monitor = lib.mkOption { type = lib.types.str; };
        };
      });
      default = [ ];
      description = "Declarative workspace-to-monitor bindings.";
    };

    idle = {
      screensaverTimeout = lib.mkOption {
        type = lib.types.ints.positive;
        default = 1500;
        description = "Idle timeout (seconds) before starting screensaver.";
      };
      lockTimeout = lib.mkOption {
        type = lib.types.ints.positive;
        default = 2500;
        description = "Idle timeout (seconds) before locking session.";
      };
      dpmsTimeout = lib.mkOption {
        type = lib.types.ints.positive;
        default = cfg.idle.lockTimeout + 30;
        defaultText = lib.literalExpression "config.my.desktop.idle.lockTimeout + 30";
        description = "Idle timeout (seconds) before turning monitors off via DPMS (runs after lock).";
      };
      suspendTimeout = lib.mkOption {
        type = lib.types.ints.positive;
        default = 35000;
        description = "Idle timeout (seconds) before suspending the system.";
      };
      dimOnIdle = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Dim screen backlight via brightnessctl when entering screensaver.";
      };
      dimLevel = lib.mkOption {
        type = lib.types.str;
        default = "10%";
        description = "Brightness level applied when dimOnIdle triggers.";
      };
      resumeBrightness = lib.mkOption {
        type = lib.types.str;
        default = "60%";
        description = "Fallback brightness level restored on resume when dimOnIdle is enabled.";
      };
    };
  };
}
