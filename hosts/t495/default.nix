{ pkgs, ... }:
{
  imports = [
    ./hardware-configuration.nix
    ./disko.nix
    ../../modules/nixos.nix
    ../../users/waktu.nix
    ../../users/sumriri.nix
    ../../users/sword.nix
  ];

  environment.systemPackages = with pkgs; [
    bottom
    git
    helix
  ];

  mine = {
    system = {
      hostName = "t495";
      nixcfgPull = {
        enable = true;
        allowReboot = false;
      };
      externalInterface = "wlp1s0";
      renderGroupGid = 303;
      fish.enable = true;
      _1password.enable = true;
      avahi.enable = true;
      niri.enable = true;
      openssh.outbound.enable = true;
      printing.enable = true;
      steam.enable = true;
      steambox.enable = true;
      theme = {
        enable = true;
        background = "000000";
        terminalOpacity = 1.0;
        fontSizes = {
          applications = 10;
          terminal = 11;
          popups = 9;
        };
      };
      remoteAccess = {
        enable = true;
        authorizedKeys = [ "redtruck" ];
      };
      teamspeak-client.enable = true;
    };
  };
  home-manager.users = {
    waktu = {
      mine.user = {
        _1password.enable = true;
        alacritty.enable = true;
        battery-notifications.enable = true;
        direnv.enable = true;
        firefox.enable = true;
        fish.enable = true;
        fuzzel.enable = true;
        gh.enable = true;
        git.enable = true;
        helix = {
          enable = true;
          lsp = {
            css.enable = true;
            html.enable = true;
            javascript.enable = true;
            json.enable = true;
            jsx.enable = true;
            kdl.enable = true;
            markdown.enable = true;
            nix.enable = true;
            rust.enable = true;
            toml.enable = true;
            tsx.enable = true;
            typescript.enable = true;
            yaml.enable = true;
          };
        };
        keybase.enable = true;
        lazygit.enable = true;
        mako.enable = true;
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
    };
    sumriri.mine.user.steambox.autoStart.enable = true;
    sword.mine.user.steambox.autoStart.enable = true;
  };
}
