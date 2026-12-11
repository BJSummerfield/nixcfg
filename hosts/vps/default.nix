{
  pkgs,
  config,
  modulesPath,
  ...
}:
{
  imports = [
    ./disko.nix
    ../../modules/nixos.nix
    ../../users/waktu.nix
    "${modulesPath}/profiles/qemu-guest.nix"
  ];

  nixpkgs.hostPlatform = "x86_64-linux";

  mine.system.boot.mode = "grub-bios";

  zramSwap = {
    enable = true;
    memoryPercent = 25;
  };

  environment.pathsToLink = [
    "/share/applications"
    "/share/xdg-desktop-portal"
  ];
  environment.systemPackages = with pkgs; [
    bottom
    git
    helix
  ];

  sops.secrets.stalwart-mail-admin-pw = {
    sopsFile = ../../secrets/hosts/vps.yaml;
    mode = "0400";
    uid = config.mine.system.stalwart.uidBase;
  };
  sops.secrets.namecheap-api-key = {
    sopsFile = ../../secrets/hosts/vps.yaml;
    mode = "0400";
    uid = config.mine.system.stalwart.uidBase;
  };
  sops.secrets.restic-b2-env = {
    sopsFile = ../../secrets/services/restic-b2.yaml;
    mode = "0400";
  };
  sops.secrets.restic-repo-password = {
    sopsFile = ../../secrets/hosts/vps.yaml;
    mode = "0400";
  };

  mine = {
    system = {
      hostName = "vps";
      autoUpgrade.enable = true;
      privateCache.enable = true;
      wheelNeedsPassword = false;
      externalInterface = "enp1s0";
      fish.enable = true;
      ari-photo = {
        enable = false;
        sopsFile = ../../secrets/hosts/vps.yaml;
        mail = {
          username = "ari@summerfieldphotography.com";
          fromAddress = "no-reply@summerfieldphotography.com";
          inboxAddress = "ari@summerfieldphotography.com";
        };
      };
      stalwart = {
        enable = true;
        publicAccess = true;
        publicAddress = "178.104.51.195";
        adminPasswordFile = config.sops.secrets.stalwart-mail-admin-pw.path;
        acme.staging = false;
        extraDomains = [ "summerfieldphotography.com" ];
        accounts = {
          brian.description = "Brian Summerfield";
          ari = {
            description = "Ari Summerfield";
            domain = "summerfieldphotography.com";
          };
        };
        namecheap = {
          apiUser = "bjsummerfield";
          clientIp = config.mine.system.stalwart.publicAddress;
          apiKeyFile = config.sops.secrets.namecheap-api-key.path;
        };
      };
      # sudo tailscale up --advertise-tags=tag:vps --accept-dns=false
      remoteAccess.enable = true;
      teamspeak-server = {
        enable = true;
        publicAccess = true;
      };
      switchyard = {
        enable = true;
        eventTimeZone = "America/Chicago";
      };
    };
    backups = {
      enable = true;
      repository = "s3:s3.us-east-005.backblazeb2.com/spacefunk-nix-backups/vps";
      b2EnvFile = config.sops.secrets.restic-b2-env.path;
      repoPasswordFile = config.sops.secrets.restic-repo-password.path;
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
