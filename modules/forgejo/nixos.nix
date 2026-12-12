# Once the container is running, from the host:
#   sudo nixos-container root-login forgejo
#   tailscale up --hostname=forge --advertise-tags=tag:forge
#   tailscale serve --bg 3000
#   su -s /bin/sh forgejo -c 'forgejo --work-path /var/lib/forgejo admin user create --admin --username waktu --email <address> --random-password'
# Git over SSH: ssh://forgejo@forge.<tailnet>.ts.net:2222/<owner>/<repo>.git
{ lib, config, ... }:
let
  cfg = config.mine.system.forgejo;
  tailscaleDir = "/var/lib/tailscale-forgejo";
  httpPort = 3000;
  sshPort = 2222;
  domain = "forge.mist-gamma.ts.net";
  stateDir = "/var/lib/nixos-containers/forgejo/var/lib/forgejo";
in
{
  options.mine.system.forgejo = {
    enable = lib.mkEnableOption "Forgejo git server container, reachable over the tailnet";

    uidBase = lib.mkOption {
      type = lib.types.ints.positive;
      default = 1179648;
      description = ''
        First host uid of the container's user namespace; container root
        runs as this uid on the host. Forgejo's data lives in the
        container's own root, which nspawn maps; the tailscale state
        directory is idmapped and keeps its host owner.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    networking.nat = {
      enable = true;
      internalInterfaces = [ "ve-forgejo" ];
      externalInterface = config.mine.system.externalInterface;
    };

    systemd.tmpfiles.rules = [ "d ${tailscaleDir} 0700 root root -" ];

    mine.backups = {
      paths = [ stateDir ];
      stopContainers = [ "forgejo" ];
    };

    containers.forgejo = {
      autoStart = true;
      privateNetwork = true;
      privateUsers = cfg.uidBase;
      extraFlags = [
        "--private-users-ownership=auto"
        "--bind=${tailscaleDir}:/var/lib/tailscale:idmap"
      ];
      hostAddress = "192.168.100.54";
      localAddress = "192.168.100.55";

      allowedDevices = [
        {
          modifier = "rwm";
          node = "/dev/net/tun";
        }
      ];

      bindMounts = {
        "/dev/net/tun" = {
          hostPath = "/dev/net/tun";
          isReadOnly = false;
        };
      };

      config =
        { config, pkgs, ... }:
        {
          services.forgejo = {
            enable = true;
            package = pkgs.forgejo;
            database.type = "sqlite3";
            settings = {
              server = {
                DOMAIN = domain;
                ROOT_URL = "https://${domain}/";
                PROTOCOL = "http";
                HTTP_ADDR = "127.0.0.1";
                HTTP_PORT = httpPort;
                START_SSH_SERVER = true;
                SSH_DOMAIN = domain;
                SSH_PORT = sshPort;
                SSH_LISTEN_PORT = sshPort;
              };
              service = {
                DISABLE_REGISTRATION = true;
                REQUIRE_SIGNIN_VIEW = true;
              };
              session.COOKIE_SECURE = true;
              webhook.ALLOWED_HOST_LIST = "*.mist-gamma.ts.net,100.64.0.0/10";
              authorized_integration.ALLOWED_DOMAINS = domain;
            };
          };

          environment.systemPackages = [ config.services.forgejo.package ];

          services.tailscale.enable = true;

          networking = {
            nameservers = [
              "9.9.9.9"
              "1.1.1.1"
            ];
            firewall = {
              enable = true;
              allowedUDPPorts = [ config.services.tailscale.port ];
              interfaces.tailscale0.allowedTCPPorts = [
                443
                sshPort
              ];
            };
          };

          system.stateVersion = "26.11";
        };
    };
  };
}
