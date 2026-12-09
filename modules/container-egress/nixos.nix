{ lib, config, ... }:
let
  inherit (lib)
    concatMapStrings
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
    mapAttrsToList (
      name: nets:
      concatMapStrings (net: ''
        iptables -w -A container-egress -i ve-${name} -m conntrack --ctorigdst ${net} -j RETURN
      '') nets
    ) cfg.lanAllowed
  );
  hook = "nixos-filter-forward -i ve-+ -m conntrack --ctstate NEW -j container-egress";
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
    assertions = mapAttrsToList (name: _: {
      assertion = config.containers ? ${name};
      message = "mine.system.containerEgress.lanAllowed.${name}: there is no container named ${name}";
    }) cfg.lanAllowed;

    networking.nat = {
      extraCommands = ''
        iptables -w -N container-egress 2>/dev/null || iptables -w -F container-egress
      ''
      + exceptions
      + ''
        iptables -w -A container-egress -p udp --dport 41641 -j RETURN
        for net in ${concatStringsSep " " privateRanges}; do
          iptables -w -A container-egress -m conntrack --ctorigdst "$net" -j DROP
        done
        iptables -w -I ${hook}
      '';
      extraStopCommands = ''
        iptables -w -D ${hook} 2>/dev/null || true
        iptables -w -F container-egress 2>/dev/null || true
        iptables -w -X container-egress 2>/dev/null || true
      '';
    };
  };
}
