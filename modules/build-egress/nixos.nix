{ lib, config, ... }:
let
  cfg = config.mine.system.buildEgress;
  gid = toString config.ids.gids.nixbld;
in
{
  options.mine.system.buildEgress.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.mine.system.devboxes != { };
    defaultText = lib.literalExpression "config.mine.system.devboxes != { }";
    description = ''
      Drop connections from Nix build users to private, tailnet, loopback,
      link-local and multicast addresses, DNS excepted. Fixed-output builds
      run in the host's network namespace, so without this a build submitted
      through the daemon socket by a container reaches the LAN as the host.
      Substitution by the daemon itself runs as root and is unaffected.
    '';
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.networking.nftables.enable;
        message = "mine.system.buildEgress needs networking.nftables.enable";
      }
    ];

    networking.nftables.tables.build-egress = {
      family = "inet";
      content = ''
        set private4 {
          type ipv4_addr
          flags interval
          elements = { 10.0.0.0/8, 127.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 100.64.0.0/10, 169.254.0.0/16, 224.0.0.0/4 }
        }

        set private6 {
          type ipv6_addr
          flags interval
          elements = { ::1/128, fc00::/7, fe80::/10, ff00::/8 }
        }

        chain output {
          type filter hook output priority filter; policy accept;
          meta skgid ${gid} jump build
        }

        chain build {
          meta l4proto { tcp, udp } th dport 53 accept
          ip daddr @private4 drop
          ip6 daddr @private6 drop
        }
      '';
    };
  };
}
