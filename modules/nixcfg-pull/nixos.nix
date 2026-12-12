{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.mine.system.nixcfgPull;
  hostSecrets = ../../secrets/hosts/${config.mine.system.hostName}.yaml;
  pull = pkgs.writeShellApplication {
    name = "nixcfg-pull";
    runtimeInputs = with pkgs; [
      coreutils
      curl
      jq
      config.nix.package
      config.system.build.nixos-rebuild
      systemd
    ];
    text = builtins.readFile ./pull.sh;
  };
in
{
  options.mine.system.nixcfgPull = {
    enable = lib.mkEnableOption "switching nightly to the system the nixcfg builder published for this host in the Garage cache";

    endpoint = lib.mkOption {
      type = lib.types.str;
      default = "http://garage.mist-gamma.ts.net:3900";
      description = "Garage S3 endpoint URL, with its scheme.";
    };

    bucket = lib.mkOption {
      type = lib.types.str;
      default = "nix-cache";
    };

    publicKey = lib.mkOption {
      type = lib.types.str;
      default = "nixcfg-cache-1:IMzev4fSnLjZMJKG6717dtbZYGio1CtCKcst1JK/n64=";
      description = "Public half of the builder's cache signing key.";
    };

    schedule = lib.mkOption {
      type = lib.types.str;
      default = "04:00";
      description = ''
        systemd OnCalendar expression for the nightly pull. A run missed
        while the host was off or asleep happens at the next boot or wake.
      '';
    };

    allowReboot = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Reboot when the new system has a different kernel, initrd or kernel
        modules; otherwise switch in place and leave the new kernel for the
        next reboot.
      '';
    };

  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !config.mine.system.privateCache.enable;
        message = ''
          mine.system.nixcfgPull and mine.system.privateCache cannot both be
          enabled: privateCache puts AWS credentials in the nix-daemon
          environment, which Nix prefers over the garage profile, so every
          Garage request would fail.
        '';
      }
    ];

    sops.secrets = {
      garage-key-id = {
        sopsFile = hostSecrets;
        restartUnits = [ "nix-daemon.service" ];
      };
      garage-secret-key = {
        sopsFile = hostSecrets;
        restartUnits = [ "nix-daemon.service" ];
      };
    };

    sops.templates."garage-aws-credentials" = {
      content = ''
        [garage]
        aws_access_key_id = ${config.sops.placeholder.garage-key-id}
        aws_secret_access_key = ${config.sops.placeholder.garage-secret-key}
      '';
      restartUnits = [ "nix-daemon.service" ];
    };

    nix.settings = {
      substituters = lib.mkBefore [
        "s3://${cfg.bucket}?endpoint=${cfg.endpoint}&region=garage&profile=garage"
      ];
      trusted-public-keys = [ cfg.publicKey ];
    };

    systemd.services.nix-daemon.environment.AWS_SHARED_CREDENTIALS_FILE =
      config.sops.templates."garage-aws-credentials".path;

    systemd.services.nixcfg-pull = {
      description = "Switch to the system the nixcfg builder published for this host";
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      restartIfChanged = false;
      unitConfig.X-StopOnRemoval = false;
      environment = {
        HOST = config.mine.system.hostName;
        ENDPOINT = cfg.endpoint;
        BUCKET = cfg.bucket;
        REGION = "garage";
        KEY_ID_FILE = config.sops.secrets.garage-key-id.path;
        SECRET_KEY_FILE = config.sops.secrets.garage-secret-key.path;
        ALLOW_REBOOT = if cfg.allowReboot then "1" else "0";
        NIX_REMOTE = "daemon";
      };
      serviceConfig = {
        Type = "oneshot";
        ExecStart = lib.getExe pull;
        StateDirectory = "nixcfg-pull";
      };
    };

    systemd.timers.nixcfg-pull = {
      wantedBy = [ "timers.target" ];
      timerConfig.OnCalendar = cfg.schedule;
    };
  };
}
