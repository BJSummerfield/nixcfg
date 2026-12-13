{ pkgs, config, ... }:
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos.nix
    ../../users/waktu.nix
  ];

  environment.systemPackages = with pkgs; [
    bottom
    git
    helix
    intel-gpu-tools
  ];

  sops.secrets.restic-b2-env = {
    sopsFile = ../../secrets/services/restic-b2.yaml;
    mode = "0400";
  };
  sops.secrets.restic-repo-password = {
    sopsFile = ../../secrets/hosts/paynefield.yaml;
    mode = "0400";
  };
  sops.secrets.keybase-webhook-url = {
    sopsFile = ../../secrets/hosts/paynefield.yaml;
    mode = "0400";
    uid = config.mine.system.valheim-server.uidBase;
  };
  sops.secrets.garage-env = {
    sopsFile = ../../secrets/hosts/paynefield.yaml;
    mode = "0400";
    uid = config.mine.system.garage.uidBase;
  };
  sops.secrets.hass-mqtt-valetudo-pw = {
    sopsFile = ../../secrets/hosts/paynefield.yaml;
    mode = "0400";
    uid = config.mine.system.home-assistant.uidBase;
  };
  sops.secrets.hass-mqtt-homeassistant-pw = {
    sopsFile = ../../secrets/hosts/paynefield.yaml;
    mode = "0400";
    uid = config.mine.system.home-assistant.uidBase;
  };

  environment.pathsToLink = [
    "/share/applications"
    "/share/xdg-desktop-portal"
  ];

  mine = {
    system = {
      hostName = "paynefield";
      externalInterface = "enp1s0";
      renderGroupGid = 303;
      nixcfgPull.enable = true;
      dns-server.enable = true;
      fish.enable = true;
      remoteAccess = {
        enable = true;
        lanAccess = true;
      };
      jellyfin-server.enable = true;
      immich-server.enable = true;
      garage = {
        enable = true;
        environmentFile = config.sops.secrets.garage-env.path;
      };
      forgejo = {
        enable = true;
        issuerKeys = [
          {
            use = "sig";
            kty = "OKP";
            kid = "devbox-1";
            crv = "Ed25519";
            alg = "EdDSA";
            x = "W0kVo5ewidb36Tfibal7qekBm76t8bcn4m0MQZe24W4";
          }
        ];
      };
      home-assistant = {
        enable = true;
        valetudoMqttPasswordFile = config.sops.secrets.hass-mqtt-valetudo-pw.path;
        homeassistantMqttPasswordFile = config.sops.secrets.hass-mqtt-homeassistant-pw.path;
      };
      containerEgress.lanAllowed.hass = [ "192.168.0.126/32" ];
      valheim-server = {
        enable = true;
        notifyUrlFile = config.sops.secrets.keybase-webhook-url.path;
        worldName = "janky";
        password = "beefcake";
        modifiers = {
          resources = "most";
          deathpenalty = "casual";
          raids = "muchless";
          portals = "casual";
        };
      };
    };
    backups = {
      enable = true;
      repository = "s3:s3.us-east-005.backblazeb2.com/spacefunk-nix-backups/paynefield";
      b2EnvFile = config.sops.secrets.restic-b2-env.path;
      repoPasswordFile = config.sops.secrets.restic-repo-password.path;
      notifyUrlFile = config.sops.secrets.keybase-webhook-url.path;
    };
  };
  home-manager.users = {
    waktu = {
      mine.user = {
        fish.enable = true;
        helix = {
          enable = true;
          lsp = {
            nix.enable = true;
            toml.enable = true;
            yaml.enable = true;
          };
        };
      };
      programs = {
        eza.enable = true;
        starship.enable = true;
        zoxide.enable = true;
      };
    };
  };
}
