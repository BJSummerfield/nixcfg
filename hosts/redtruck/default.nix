{ config, pkgs, ... }:
{
  imports = [
    ./hardware-configuration.nix
    ./disko.nix
    ../../modules/nixos.nix
    ../../users/waktu.nix
  ];

  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  environment.systemPackages = with pkgs; [
    bottom
    git
    helix
  ];

  sops.secrets = {
    brian-p-agent-app-key.sopsFile = ../../secrets/hosts/redtruck.yaml;
    forge-issuer-key.sopsFile = ../../secrets/hosts/redtruck.yaml;
    devbox-claude-token = {
      sopsFile = ../../secrets/hosts/redtruck.yaml;
      mode = "0400";
      uid = config.mine.system.devboxes.devbox.uidBase + 1500;
    };
    garage-builder-env.sopsFile = ../../secrets/hosts/redtruck.yaml;
    nix-cache-signing-key.sopsFile = ../../secrets/hosts/redtruck.yaml;
    nixcfg-deploy-key.sopsFile = ../../secrets/hosts/redtruck.yaml;
    devbox-paseo-password = {
      sopsFile = ../../secrets/hosts/redtruck.yaml;
      mode = "0400";
      uid = config.mine.system.devboxes.devbox.uidBase;
    };
    researchbox-paseo-password = {
      sopsFile = ../../secrets/hosts/redtruck.yaml;
      mode = "0400";
      uid = config.mine.system.devboxes.research-box.uidBase;
    };
    workbox-claude-token = {
      sopsFile = ../../secrets/hosts/redtruck.yaml;
      mode = "0400";
      uid = config.mine.system.devboxes.workbox.uidBase + 1500;
    };
    workbox-env = {
      sopsFile = ../../secrets/hosts/redtruck.yaml;
      mode = "0400";
      uid = config.mine.system.devboxes.workbox.uidBase;
    };
    workbox-github-token = {
      sopsFile = ../../secrets/hosts/redtruck.yaml;
      mode = "0400";
      uid = config.mine.system.devboxes.workbox.uidBase + 1500;
    };
    workbox-paseo-password = {
      sopsFile = ../../secrets/hosts/redtruck.yaml;
      mode = "0400";
      uid = config.mine.system.devboxes.workbox.uidBase;
    };
    workbox-signing-key = {
      sopsFile = ../../secrets/hosts/redtruck.yaml;
      mode = "0400";
      uid = config.mine.system.devboxes.workbox.uidBase + 1500;
    };
  };

  mine = {
    system = {
      hostName = "redtruck";
      externalInterface = "enp34s0";
      renderGroupGid = 303;
      fish.enable = true;
      _1password.enable = true;
      avahi.enable = true;
      local-llm = {
        enable = true;
        cuda.enable = true;
      };
      makemkv.enable = true;
      nas = {
        shares.media.enable = true;
        shares.data.enable = true;
      };
      niri = {
        enable = true;
        hostConfig = ./niri.kdl;
      };
      nixcfgBuilder = {
        enable = true;
        gitUrl = "ssh://forgejo@forge.mist-gamma.ts.net:2222/waktu/nixcfg.git";
        sshKeyFile = config.sops.secrets.nixcfg-deploy-key.path;
        signingKeyFile = config.sops.secrets.nix-cache-signing-key.path;
        s3EnvironmentFile = config.sops.secrets.garage-builder-env.path;
        skipHosts = [ "redtruck" ];
      };
      nvidia.enable = true;
      openssh.outbound.enable = true;
      privateCache.enable = true;
      devboxes = {
        devbox = {
          uidBase = 524288;
          claudeTokenFile = config.sops.secrets.devbox-claude-token.path;
          paseoPasswordFile = config.sops.secrets.devbox-paseo-password.path;
          githubApp = {
            appId = "Iv23liixfnJsXgVCGlvJ";
            installationId = "191003511";
            author = {
              name = "brian-p-agent[bot]";
              email = "367115119+brian-p-agent[bot]@users.noreply.github.com";
            };
            keyFile = config.sops.secrets.brian-p-agent-app-key.path;
          };
          forgejo = {
            url = "https://forge.mist-gamma.ts.net";
            issuer = "https://forge.mist-gamma.ts.net/forge-issuer";
            audience = "u:2:ce9f6dd7-0249-4c93-8b83-ff61714cba0d";
            subject = "devbox";
            keyFile = config.sops.secrets.forge-issuer-key.path;
          };
          tailnetHostname = "devbox.mist-gamma.ts.net";
          hostAddress = "192.168.100.26";
          localAddress = "192.168.100.27";
        };
        research-box = {
          uidBase = 655360;
          claude = false;
          autoStart = false;
          paseoPasswordFile = config.sops.secrets.researchbox-paseo-password.path;
          tailnetHostname = "research-box.mist-gamma.ts.net";
          hostAddress = "192.168.100.34";
          localAddress = "192.168.100.35";
        };
        workbox = {
          uidBase = 589824;
          claudeTokenFile = config.sops.secrets.workbox-claude-token.path;
          githubTokenFile = config.sops.secrets.workbox-github-token.path;
          paseoPasswordFile = config.sops.secrets.workbox-paseo-password.path;
          signingKeyFile = config.sops.secrets.workbox-signing-key.path;
          environmentFile = config.sops.secrets.workbox-env.path;
          tailnetHostname = "workbox.mist-gamma.ts.net";
          hostAddress = "192.168.100.28";
          localAddress = "192.168.100.29";
        };
      };
      pipewire.sample-switch.enable = true;
      printing.enable = true;
      theme = {
        enable = true;
        background = "000000";
        terminalOpacity = 1.0;
      };
      steam.enable = true;
      remoteAccess = {
        enable = true;
        authorizedKeys = [ "t495" ];
      };
      teamspeak-client.enable = true;
    };
  };
  home-manager.users = {
    waktu = { config, ... }: {
      mine.user = {
        _1password.enable = true;
        alacritty.enable = true;
        direnv.enable = true;
        encode_queue.enable = true;
        firefox.enable = true;
        fish.enable = true;
        fuzzel.enable = true;
        gh.enable = true;
        git.enable = true;
        helix = {
          enable = true;
          lsp = {
            css.enable = true;
            graphql.enable = true;
            html.enable = true;
            javascript.enable = true;
            json.enable = true;
            jsx.enable = true;
            markdown.enable = true;
            nix.enable = true;
            python.enable = true;
            rust.enable = true;
            toml.enable = true;
            tsx.enable = true;
            typescript = {
              enable = true;
              formatter = "prettier";
            };
            yaml.enable = true;
          };
        };
        keybase.enable = true;
        lazygit.enable = true;
        mako.enable = true;
        obs-studio.enable = true;
        paseo-desktop.enable = true;
        polkit-kde.enable = true;
        swayidle.enable = true;
        swaylock.enable = true;
        thunderbird.enable = true;
      };

      programs = {
        eza.enable = true;
        starship.enable = true;
        zoxide.enable = true;
      };
      home.packages = with pkgs; [
        abcde
        ffmpeg
        jellyfin-tui
        jq
        mkvtoolnix-cli
        nvtopPackages.nvidia
        pgsrip
        picard
        (tesseract.override { enableLanguages = [ "eng" ]; })
      ];
      home.file =
        let
          mkLink = config.lib.file.mkOutOfStoreSymlink;
        in
        {
          "media".source = mkLink "/media";
          "games".source = mkLink "/games";
          "data1".source = mkLink "/data1";
          "data2".source = mkLink "/data2";
        };
    };
  };

  systemd.tmpfiles.rules = [
    "d /games 0755 waktu users -"
    "d /media 0755 waktu users -"
    "d /data1 0755 waktu users -"
    "d /data2 0755 waktu users -"
  ];
}
