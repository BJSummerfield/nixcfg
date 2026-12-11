# Once the container is running, from the host:
#   sudo nixos-container root-login garage
#   tailscale up --hostname=garage --advertise-tags=tag:garage
#   garage status
#   garage layout assign -z home -c 200G <node id from garage status>
#   garage layout apply --version 1
#   garage bucket create nix-cache
#   garage key create builder
#   garage bucket allow --read --write nix-cache --key builder
# and for each host that pulls from the cache:
#   garage key create host-<name>
#   garage bucket allow --read nix-cache --key host-<name>
{ lib, config, ... }:
let
  cfg = config.mine.system.garage;
  tailscaleDir = "/var/lib/tailscale-garage";
  s3Port = 3900;
in
{
  options.mine.system.garage = {
    enable = lib.mkEnableOption "Garage S3 object storage container, reachable over the tailnet";

    environmentFile = lib.mkOption {
      type = lib.types.str;
      description = ''
        Host path to a file setting GARAGE_RPC_SECRET to 64 hex characters
        (e.g. config.sops.secrets.garage-env.path). The container's systemd
        reads it, so it must be owned by uidBase. A string rather than a
        path, so a Nix path literal can't copy the secret into the store.
      '';
      example = "/run/secrets/garage-env";
    };

    uidBase = lib.mkOption {
      type = lib.types.ints.positive;
      default = 1114112;
      description = ''
        First host uid of the container's user namespace; container root
        runs as this uid on the host. Garage's data lives in the container's
        own root, which nspawn maps; the tailscale state directory is
        idmapped and keeps its host owner.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    networking.nat = {
      enable = true;
      internalInterfaces = [ "ve-garage" ];
      externalInterface = config.mine.system.externalInterface;
    };

    systemd.tmpfiles.rules = [ "d ${tailscaleDir} 0700 root root -" ];

    containers.garage = {
      autoStart = true;
      privateNetwork = true;
      privateUsers = cfg.uidBase;
      extraFlags = [
        "--private-users-ownership=auto"
        "--bind=${tailscaleDir}:/var/lib/tailscale:idmap"
      ];
      hostAddress = "192.168.100.52";
      localAddress = "192.168.100.53";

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
        "/run/host-secrets/garage-env" = {
          hostPath = cfg.environmentFile;
          isReadOnly = true;
        };
      };

      config =
        { config, pkgs, ... }:
        {
          services.garage = {
            enable = true;
            package = pkgs.garage_2;
            environmentFile = "/run/host-secrets/garage-env";
            settings = {
              replication_factor = 1;
              db_engine = "lmdb";
              metadata_dir = "/var/lib/garage/meta";
              data_dir = "/var/lib/garage/data";
              rpc_bind_addr = "127.0.0.1:3901";
              rpc_public_addr = "127.0.0.1:3901";
              s3_api = {
                api_bind_addr = "[::]:${toString s3Port}";
                s3_region = "garage";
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
              allowedUDPPorts = [ config.services.tailscale.port ];
              interfaces.tailscale0.allowedTCPPorts = [ s3Port ];
            };
          };

          system.stateVersion = "26.11";
        };
    };
  };
}
