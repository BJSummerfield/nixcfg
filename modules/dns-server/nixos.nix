# Bring-up:
#   sudo nixos-container root-login dns
#   tailscale up --hostname=dns --advertise-tags=tag:solo-node --accept-dns=false
#   tailscale serve --bg 3000
#
# Set admin password:
#   mkpasswd -m bcrypt  # generate hash
#   sudo nixos-container root-login dns && cd /var/lib/AdGuardHome
#   Edit AdGuardHome.yaml users block with the hash

{
  lib,
  config,
  ...
}:
let
  cfg = config.mine.system.dns-server;
in
{
  options.mine.system.dns-server = {
    enable = lib.mkEnableOption "Enable AdGuard Home + Unbound DNS container";

    uidBase = lib.mkOption {
      type = lib.types.ints.positive;
      default = 1048576;
      description = ''
        First host uid of the container's user namespace; container root
        runs as this uid on the host. Secrets the container's root reads
        must be owned by this uid; its state directories are idmapped and
        keep their host owners.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    networking.firewall.allowedTCPPorts = [
      53
      3000
    ];
    networking.firewall.allowedUDPPorts = [ 53 ];

    networking.nat = {
      enable = true;
      internalInterfaces = [ "ve-dns" ];
      externalInterface = config.mine.system.externalInterface;
      forwardPorts = [
        {
          sourcePort = 53;
          destination = "192.168.100.15:53";
          proto = "tcp";
        }
        {
          sourcePort = 53;
          destination = "192.168.100.15:53";
          proto = "udp";
        }
        {
          sourcePort = 3000;
          destination = "192.168.100.15:3000";
          proto = "tcp";
        }
      ];
    };

    mine.backups = lib.mkIf config.mine.backups.enable {
      paths = [ "/var/lib/adguardhome-data" ];
    };

    system.activationScripts.dns-dirs = ''
      mkdir -p /var/lib/adguardhome-data
      chmod 700 /var/lib/adguardhome-data
      mkdir -p /var/lib/tailscale-dns
      chmod 700 /var/lib/tailscale-dns
    '';

    containers.dns = {
      autoStart = true;
      privateNetwork = true;
      privateUsers = cfg.uidBase;
      extraFlags = [
        "--private-users-ownership=auto"
        "--bind=/var/lib/adguardhome-data:/var/lib/AdGuardHome:idmap"
        "--bind=/var/lib/tailscale-dns:/var/lib/tailscale:idmap"
      ];
      hostAddress = "192.168.100.14";
      localAddress = "192.168.100.15";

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
        {
          config,
          pkgs,
          lib,
          ...
        }:
        {

          environment.systemPackages = with pkgs; [
            helix
          ];

          services.unbound = {
            enable = true;
            settings = {
              server = {
                interface = [ "127.0.0.1" ];
                port = 5335;
                access-control = [ "127.0.0.0/8 allow" ];
                do-ip4 = true;
                do-ip6 = false;
                do-udp = true;
                do-tcp = true;

                hide-identity = true;
                hide-version = true;

                auto-trust-anchor-file = "/var/lib/unbound/root.key";

                harden-glue = true;
                harden-dnssec-stripped = true;
                harden-below-nxdomain = true;
                harden-referral-path = true;
                use-caps-for-id = false;

                qname-minimisation = true;
                aggressive-nsec = true;

                prefetch = true;
                prefetch-key = true;
                cache-min-ttl = 300;
                cache-max-ttl = 86400;
                msg-cache-size = "50m";
                rrset-cache-size = "100m";

                edns-buffer-size = 1232;

                private-address = [
                  "192.168.0.0/16"
                  "172.16.0.0/12"
                  "10.0.0.0/8"
                  "fd00::/8"
                  "fe80::/10"
                ];
              };
            };
          };

          services.adguardhome = {
            enable = true;
            openFirewall = false;
            mutableSettings = true;
            settings = {
              http.address = "0.0.0.0:3000";
              dns = {
                bind_hosts = [ "0.0.0.0" ];
                port = 53;
                upstream_dns = [ "127.0.0.1:5335" ];
                bootstrap_dns = [
                  "9.9.9.9"
                  "1.1.1.1"
                ];
                enable_dnssec = true;
                cache_size = 4194304;
                cache_ttl_min = 60;
                cache_ttl_max = 86400;
              };
              filtering = {
                protection_enabled = true;
                filtering_enabled = true;
              };
            };
          };

          services.tailscale.enable = true;

          networking = {
            nameservers = [
              "9.9.9.9"
              "1.1.1.1"
            ];
            firewall = {
              enable = true;
              allowedTCPPorts = [
                53
                3000
              ];
              allowedUDPPorts = [
                53
                config.services.tailscale.port
              ];
              trustedInterfaces = [ "tailscale0" ];
            };
          };

          systemd.services.unbound.serviceConfig = {
            ProtectHome = lib.mkForce true;
            PrivateTmp = lib.mkForce true;
            ProtectControlGroups = lib.mkForce true;
            ProtectKernelTunables = lib.mkForce true;
            NoNewPrivileges = lib.mkForce true;
            RestrictAddressFamilies = lib.mkForce [
              "AF_UNIX"
              "AF_INET"
              "AF_INET6"
              "AF_NETLINK"
            ];
          };

          systemd.services.adguardhome.serviceConfig = {
            DynamicUser = lib.mkForce false;
            ProtectHome = lib.mkForce true;
            PrivateTmp = lib.mkForce true;
            ProtectControlGroups = lib.mkForce true;
            ProtectKernelTunables = lib.mkForce true;
            NoNewPrivileges = lib.mkForce true;
            RestrictAddressFamilies = lib.mkForce [
              "AF_UNIX"
              "AF_INET"
              "AF_INET6"
              "AF_NETLINK"
            ];
          };

          system.stateVersion = "24.11";
        };
    };
  };
}
