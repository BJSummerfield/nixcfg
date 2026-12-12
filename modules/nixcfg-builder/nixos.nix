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
      openssh
      systemd
    ];
    text = builtins.readFile ./build.sh;
  };

  trigger = pkgs.writeShellApplication {
    name = "nixcfg-build-trigger";
    runtimeInputs = [ pkgs.systemd ];
    text = builtins.readFile ./trigger.sh;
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

    gitUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://github.com/BJSummerfield/nixcfg.git";
      description = "Git URL of the nixcfg repository, https:// or ssh://.";
    };

    branch = lib.mkOption {
      type = lib.types.str;
      default = "main";
    };

    sshKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Host path to an SSH private key with read access to the repository,
        for ssh:// URLs. Loaded into the build unit only, through
        LoadCredential.
      '';
      example = "/run/secrets/nixcfg-deploy-key";
    };

    webhookPort = lib.mkOption {
      type = lib.types.nullOr lib.types.port;
      default = null;
      description = ''
        TCP port on tailscale0 where any HTTP request starts a check of the
        branch at once. The check reads the branch head from the repository
        itself, so the request needs no authentication.
      '';
    };

    interval = lib.mkOption {
      type = lib.types.str;
      default = "5min";
      description = "Time between the end of one check and the start of the next.";
    };

    endpoint = lib.mkOption {
      type = lib.types.str;
      default = "http://garage.mist-gamma.ts.net:3900";
      description = "Garage S3 endpoint URL, with its scheme.";
    };

    bucket = lib.mkOption {
      type = lib.types.str;
      default = "nix-cache";
    };

    skipHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "nixosConfigurations that are neither built nor published.";
      example = [ "redtruck" ];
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

  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        systemd.targets.nixcfg-builder = {
          description = "nixcfg builder: timer, build and publish";
          wantedBy = [ "multi-user.target" ];
        };

        systemd.services.nixcfg-build = {
          partOf = [ "nixcfg-builder.target" ];
          description = "Build the newest nixcfg ${cfg.branch} for every host";
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          environment = {
            GIT_URL = cfg.gitUrl;
            BRANCH = cfg.branch;
            PUBLISH_UNIT = "nixcfg-publish.service";
            SKIP_HOSTS = lib.concatStringsSep " " cfg.skipHosts;
          };
          serviceConfig = {
            Type = "oneshot";
            ExecStart = lib.getExe build;
            StateDirectory = "nixcfg-build";
            LoadCredential = lib.optional (cfg.sshKeyFile != null) "deploy-key:${cfg.sshKeyFile}";
          };
        };

        systemd.timers.nixcfg-build = {
          wantedBy = [ "nixcfg-builder.target" ];
          partOf = [ "nixcfg-builder.target" ];
          timerConfig = {
            OnBootSec = cfg.interval;
            OnUnitInactiveSec = cfg.interval;
          };
        };

        systemd.services.nixcfg-publish = {
          partOf = [ "nixcfg-builder.target" ];
          description = "Sign and upload built nixcfg systems to Garage";
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          environment = {
            PENDING = "/var/lib/nixcfg-build/pending";
            ENDPOINT = cfg.endpoint;
            BUCKET = cfg.bucket;
            REGION = "garage";
            HOME = "/run/nixcfg-publish";
          };
          serviceConfig = {
            Type = "oneshot";
            ExecStart = lib.getExe publish;
            DynamicUser = true;
            RuntimeDirectory = "nixcfg-publish";
            LoadCredential = [
              "signing-key:${cfg.signingKeyFile}"
              "garage-env:${cfg.s3EnvironmentFile}"
            ];
            ReadWritePaths = [ "/nix/var/nix/daemon-socket" ];
          };
        };
      }
      (lib.mkIf (cfg.webhookPort != null) {
        systemd.sockets.nixcfg-build-trigger = {
          description = "Start a nixcfg build on any HTTP request";
          wantedBy = [ "nixcfg-builder.target" ];
          partOf = [ "nixcfg-builder.target" ];
          listenStreams = [ (toString cfg.webhookPort) ];
          socketConfig.Accept = true;
        };

        systemd.services."nixcfg-build-trigger@" = {
          description = "Start a nixcfg build for one webhook request";
          environment.BUILD_UNIT = "nixcfg-build.service";
          serviceConfig = {
            ExecStart = lib.getExe trigger;
            StandardInput = "socket";
            StandardOutput = "socket";
            StandardError = "journal";
          };
        };

        networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ cfg.webhookPort ];
      })
    ]
  );
}
