{ lib, config, ... }:
let
  inherit (lib)
    mkOption
    mkEnableOption
    mkIf
    types
    mkMerge
    ;
  cfg = config.mine.system;
  bootCfg = cfg.boot;
  containerAddresses = lib.concatLists (
    lib.mapAttrsToList (
      name: container:
      map (address: { inherit name address; }) (
        lib.filter (address: address != null) [
          container.hostAddress
          container.localAddress
        ]
      )
    ) config.containers
  );
  uidBases = lib.filter builtins.isInt (
    lib.mapAttrsToList (_: container: container.privateUsers) config.containers
  );
  sharedAddresses = lib.filter (
    address: lib.count (entry: entry.address == address) containerAddresses > 1
  ) (lib.unique (map (entry: entry.address) containerAddresses));
in
{
  options.mine.system = {
    hostName = mkOption {
      type = types.str;
      description = "The hostname";
    };

    externalInterface = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "External network interface for container NAT";
    };

    renderGroupGid = mkOption {
      type = types.nullOr types.int;
      default = null;
      description = "GID of the render group on the host for GPU passthrough";
    };

    wheelNeedsPassword = mkOption {
      type = types.bool;
      default = true;
      description = "Whether members of the wheel group must enter a password for sudo.";
    };

    autoUpgrade.enable = mkEnableOption "automatic system upgrades from the flake";

    privateCache.enable = mkEnableOption "the shared B2 binary cache as a substituter";

    boot = {
      mode = mkOption {
        type = types.enum [
          "systemd-boot"
          "grub-bios"
          "extlinux"
        ];
        default = "systemd-boot";
        description = ''
          Bootloader mode. "systemd-boot" (default) requires an ESP partition;
          "grub-bios" is for BIOS/legacy VMs with a BIOS boot partition (EF02);
          "extlinux" is for U-Boot boards such as the Raspberry Pi.
        '';
      };
    };
  };

  config = mkMerge [
    {
      assertions = [
        {
          assertion =
            lib.all (base: base >= 65536 && lib.mod base 65536 == 0) uidBases
            && lib.length uidBases == lib.length (lib.unique uidBases);
          message = "Container privateUsers bases must be distinct multiples of 65536: ${
            lib.concatMapStringsSep ", " toString uidBases
          }";
        }
        {
          assertion = sharedAddresses == [ ];
          message = "Containers share an address: ${
            lib.concatMapStringsSep "; " (
              address:
              "${address} (${
                lib.concatMapStringsSep ", " (entry: entry.name) (
                  lib.filter (entry: entry.address == address) containerAddresses
                )
              })"
            ) sharedAddresses
          }";
        }
      ];

      boot.consoleLogLevel = 3;

      system.stateVersion = "26.05";

      networking.networkmanager.enable = true;
      networking.hostName = cfg.hostName;
      networking.nftables.enable = true;
      time.timeZone = "America/Chicago";

      security.sudo.wheelNeedsPassword = cfg.wheelNeedsPassword;
      sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];

      nix = {
        settings.experimental-features = [
          "nix-command"
          "flakes"
        ];
        gc = {
          automatic = true;
          options = "--delete-older-than 14d";
        };
        optimise.automatic = true;
      };
    }

    (mkIf cfg.autoUpgrade.enable {
      system.autoUpgrade = {
        enable = true;
        flake = "github:BJSummerfield/nixcfg/verified";
        dates = "04:00";
        allowReboot = true;
        rebootWindow = {
          lower = "03:00";
          upper = "05:00";
        };
      };
    })

    (mkIf cfg.privateCache.enable {
      sops.secrets = {
        nix-cache-key-id = {
          sopsFile = ../../secrets/services/nix-cache-b2.yaml;
          restartUnits = [ "nix-daemon.service" ];
        };
        nix-cache-secret-key = {
          sopsFile = ../../secrets/services/nix-cache-b2.yaml;
          restartUnits = [ "nix-daemon.service" ];
        };
      };

      sops.templates = {
        "nix-cache-b2.env" = {
          content = ''
            AWS_ACCESS_KEY_ID=${config.sops.placeholder."nix-cache-key-id"}
            AWS_SECRET_ACCESS_KEY=${config.sops.placeholder."nix-cache-secret-key"}
          '';
          restartUnits = [ "nix-daemon.service" ];
        };
        "nix-cache-b2.ini".content = ''
          [default]
          aws_access_key_id = ${config.sops.placeholder."nix-cache-key-id"}
          aws_secret_access_key = ${config.sops.placeholder."nix-cache-secret-key"}
        '';
      };

      nix.settings = {
        substituters = [
          "s3://spacefunk-nix-cache?endpoint=s3.us-east-005.backblazeb2.com&region=us-east-005"
        ];
        trusted-public-keys = [
          "spacefunk-nix-cache-1:y3hr8PFKky16X7YDVH/PUDUG4gGEtrYcthUWKL4XrA4="
        ];
      };

      systemd.services.nix-daemon.serviceConfig.EnvironmentFile =
        config.sops.templates."nix-cache-b2.env".path;

      systemd.services.nixos-upgrade = mkIf cfg.autoUpgrade.enable {
        serviceConfig.EnvironmentFile = config.sops.templates."nix-cache-b2.env".path;
      };

      systemd.tmpfiles.rules = [
        "d /root/.aws 0700 root root -"
        "L+ /root/.aws/credentials - - - - ${config.sops.templates."nix-cache-b2.ini".path}"
      ];
    })

    (mkIf (bootCfg.mode == "systemd-boot") {
      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;
    })

    (mkIf (bootCfg.mode == "grub-bios") {
      boot.loader.grub.enable = true;
    })

    (mkIf (bootCfg.mode == "extlinux") {
      boot.loader.grub.enable = false;
      boot.loader.generic-extlinux-compatible.enable = true;
    })
  ];
}
