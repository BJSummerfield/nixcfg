{ lib, config, ... }:
let
  inherit (lib)
    concatStrings
    concatStringsSep
    mapAttrsToList
    mkIf
    mkOption
    types
    ;
  cfg = config.mine.system.containerEgress;
  privateRanges = [
    "10.0.0.0/8"
    "172.16.0.0/12"
    "192.168.0.0/16"
    "100.64.0.0/10"
    "169.254.0.0/16"
    "224.0.0.0/4"
  ];
  exceptions = concatStrings (
    mapAttrsToList (name: nets: ''
      iifname "ve-${name}" ct original ip daddr { ${concatStringsSep ", " nets} } accept
    '') cfg.lanAllowed
  );
in
{
  options.mine.system.containerEgress.lanAllowed = mkOption {
    type = types.attrsOf (types.listOf types.str);
    default = { };
    example = {
      hass = [ "192.168.1.50/32" ];
    };
    description = ''
      Private destinations, in CIDR form, that a container may open new
      connections to, keyed by container name. Every other new connection
      from a container's ve-<name> interface to a private, tailnet,
      link-local or multicast range is dropped. Ranges are matched against
      the address the container asked for, before any NAT, so a connection
      to a public address that the host reflects back inward still passes.
      Connections that start outside the container, such as forwarded ports,
      are unaffected.
    '';
  };

  config = mkIf config.networking.nat.enable {
    assertions = [
      {
        assertion = config.networking.nftables.enable;
        message = "mine.system.containerEgress needs networking.nftables.enable on hosts with NAT";
      }
    ]
    ++ mapAttrsToList (name: _: {
      assertion = config.containers ? ${name};
      message = "mine.system.containerEgress.lanAllowed.${name}: there is no container named ${name}";
    }) cfg.lanAllowed;

    networking.nftables.tables.container-egress = {
      family = "inet";
      content = ''
        set private {
          type ipv4_addr
          flags interval
          elements = { ${concatStringsSep ", " privateRanges} }
        }

        chain forward {
          type filter hook forward priority filter; policy accept;
          iifname "ve-*" ct state new jump container
        }

        chain container {
          ${exceptions}
          udp dport 41641 accept
          ct original ip daddr @private drop
        }
      '';
    };
  };
}
