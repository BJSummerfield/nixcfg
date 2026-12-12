{ inputs, ... }: {
  imports = [
    inputs.sops-nix.nixosModules.sops
    ./_1password/nixos.nix
    ./ari-photo/nixos.nix
    ./avahi/nixos.nix
    ./backups/nixos.nix
    ./build-egress/nixos.nix
    ./container-egress/nixos.nix
    ./dns-server/nixos.nix
    ./filesystems
    ./fish/nixos.nix
    ./forgejo/nixos.nix
    ./gamescope/nixos.nix
    ./garage/nixos.nix
    ./home-assistant/nixos.nix
    ./immich-server/nixos.nix
    ./jellyfin-server/nixos.nix
    ./jellybox/nixos.nix
    ./local-llm/nixos.nix
    ./makemkv/nixos.nix
    ./niri/nixos.nix
    ./nixcfg-builder/nixos.nix
    ./nvidia/nixos.nix
    ./openssh/nixos.nix
    ./devbox/nixos.nix
    ./pipewire/nixos.nix
    ./printing/nixos.nix
    ./remote-access/nixos.nix
    ./stalwart/nixos.nix
    ./steam/nixos.nix
    ./steambox/nixos.nix
    ./streamer/nixos.nix
    ./switchyard/nixos.nix
    ./system/nixos.nix
    ./tailscale/nixos.nix
    ./teamspeak-client/nixos.nix
    ./teamspeak-server/nixos.nix
    ./theme/nixos.nix
    ./unfree/nixos.nix
    ./users/nixos.nix
    ./valheim-server/nixos.nix
  ];

  home-manager.sharedModules = [
    ./home.nix
  ];
}
