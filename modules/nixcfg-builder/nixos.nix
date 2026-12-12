{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.mine.system.nixcfgBuilder;

  build = pkgs.writeShellApplication {
    name = "nixcfg-build";
    runtimeInputs = with pkgs; [
      coreutils
      git
      jq
      config.nix.package
      systemd
      util-linux
    ];
    text = builtins.readFile ./build.sh;
  };

  publish = pkgs.writeShellApplication {
    name = "nixcfg-publish";
    runtimeInputs = with pkgs; [
      coreutils
      curl
      gnused
      jq
      config.nix.package
    ];
    text = builtins.readFile ./publish.sh;
  };
in
{
  options.mine.system.nixcfgBuilder = {
    enable = lib.mkEnableOption "building the newest commit of nixcfg for every host and publishing it to the Garage cache";

    repo = lib.mkOption {
      type = lib.types.str;
      default = "BJSummerfield/nixcfg";
      description = "Public GitHub repository to build, as owner/name.";
    };

    branch = lib.mkOption {
      type = lib.types.str;
      default = "main";
    };

    interval = lib.mkOption {
      type = lib.types.str;
      default = "5min";
      description = "Time between the end of one check and the start of the next.";
    };

    endpoint = lib.mkOption {
      type = lib.types.str;
      default = "garage.mist-gamma.ts.net:3900";
      description = "Garage S3 endpoint as host:port, reached over plain HTTP.";
    };

    bucket = lib.mkOption {
      type = lib.types.str;
      default = "nix-cache";
    };

    signingKeyFile = lib.mkOption {
      type = lib.types.str;
      description = ''
        Host path to the Nix cache secret key. Read only by the publish unit,
        through LoadCredential, so it never reaches the nix-daemon or a build.
      '';
      example = "/run/secrets/nix-cache-signing-key";
    };

    s3EnvironmentFile = lib.mkOption {
      type = lib.types.str;
      description = ''
        Host path to a file with AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY
        lines for a Garage key with write access to the bucket. Read only by
        the publish unit, through LoadCredential.
      '';
      example = "/run/secrets/garage-builder-env";
    };

    lockFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Lock shared with other heavy Nix work on the host. When the file
        exists and is held, the check is skipped until the next interval.
      '';
    };

    memoryMax = lib.mkOption {
      type = lib.types.str;
      default = "24G";
      description = ''
        Hard memory limit for the build unit. Builds run in the unit's own
        cgroup because the unit uses the store directly instead of the
        nix-daemon, so the limit covers every compiler it starts.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.nixcfg-build = {
      description = "Build the newest ${cfg.repo} ${cfg.branch} for every host";
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      environment = {
        REPO = cfg.repo;
        BRANCH = cfg.branch;
        LOCK_FILE = lib.optionalString (cfg.lockFile != null) cfg.lockFile;
        PUBLISH_UNIT = "nixcfg-publish.service";
        NIX_REMOTE = "local";
        HOME = "/root";
      };
      serviceConfig = {
        Type = "oneshot";
        ExecStart = lib.getExe build;
        StateDirectory = "nixcfg-build";
        MemoryMax = cfg.memoryMax;
        MemorySwapMax = 0;
        CPUWeight = 20;
        Nice = 10;
        IOSchedulingClass = "idle";
      };
    };

    systemd.timers.nixcfg-build = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = cfg.interval;
        OnUnitInactiveSec = cfg.interval;
      };
    };

    systemd.services.nixcfg-publish = {
      description = "Sign and upload built nixcfg systems to Garage";
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      environment = {
        PENDING = "/var/lib/nixcfg-build/pending";
        ENDPOINT = cfg.endpoint;
        BUCKET = cfg.bucket;
        REGION = "garage";
        HOME = "/tmp";
        XDG_CACHE_HOME = "/tmp";
      };
      serviceConfig = {
        Type = "oneshot";
        ExecStart = lib.getExe publish;
        DynamicUser = true;
        LoadCredential = [
          "signing-key:${cfg.signingKeyFile}"
          "garage-env:${cfg.s3EnvironmentFile}"
        ];
        ReadWritePaths = [ "/nix/var/nix/daemon-socket" ];
      };
    };
  };
}
