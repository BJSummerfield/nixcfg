# Once an instance is running, substituting its attribute name for <name>:
# sudo nixos-container root-login <name>
# tailscale up --hostname=<name> --advertise-tags=tag:devbox
# tailscale serve --bg 6767
{
  config,
  lib,
  inputs,
  ...
}:
let
  inherit (lib)
    mapAttrs
    mapAttrsToList
    mkIf
    mkOption
    types
    ;
  cfg = config.mine.system.devboxes;
  bases = lib.filter (b: b != null) (mapAttrsToList (_: box: box.uidBase) cfg);
in
{
  imports = [
    ./ghbroker.nix
    ./forgebroker.nix
  ];

  options.mine.system.devboxes = mkOption {
    default = { };
    description = ''
      Coding-agent containers, keyed by container name. Presence in this
      attrset is what enables a container - there is no separate enable
      flag, matching how `containers.*` itself reads.
    '';
    example = lib.literalExpression ''
      {
        devbox = {
          githubTokenFile = config.sops.secrets.devbox-github-token.path;
          paseoPasswordFile = config.sops.secrets.devbox-paseo-password.path;
          tailnetHostname = "devbox.mist-gamma.ts.net";
          hostAddress = "192.168.100.26";
          localAddress = "192.168.100.27";
        };
      }
    '';
    type = types.attrsOf (
      types.submodule {
        options = {
          githubTokenFile = mkOption {
            type = types.nullOr types.path;
            default = null;
            description = ''
              Path on the host to a file containing only a GitHub fine-grained
              PAT, scoped to an explicit repository allowlist with Contents and
              Pull requests read/write. Pushes to protected branches are stopped
              by a GitHub ruleset, not by the token - fine-grained PATs have no
              branch dimension. Typically the decrypted path from sops-nix.

              Must be readable by the container's agent uid: the credential
              helper and `gh` both `cat` this file as agent, and this container
              runs with PRIVATE_USERS=no so that uid is a plain host uid, not a
              namespaced one. sops-nix's default (`mode = "0400"`, `owner =
              "root"`) is unreadable to it. sops-nix's `owner` takes a host
              *username*, and no host user has uid 1500 (the container agent's
              pinned uid, chosen deliberately outside the host's uid range - see
              container.nix), so `owner` cannot name this uid at all. Set
              `mode = "0440"` with `group = "users"` instead (gid 100, which
              exists on the host and is the container agent's primary group).

              null leaves this instance without GitHub access: no credential
              helper and no `gh`.
            '';
            example = "/run/secrets/devbox-github-token";
          };

          githubApp = mkOption {
            type = types.nullOr (
              types.submodule {
                options = {
                  appId = mkOption {
                    type = types.str;
                    description = "Client ID or numeric App ID of the GitHub App, used as the JWT issuer.";
                    example = "Iv23liExampleClient";
                  };
                  installationId = mkOption {
                    type = types.str;
                    description = "ID of the App installation whose repositories this instance may reach.";
                    example = "12345678";
                  };
                  keyFile = mkOption {
                    type = types.str;
                    description = ''
                      Host path to the App's private key in PEM form, typically
                      the decrypted path from sops-nix with its default
                      root-only mode. systemd hands it to the broker through
                      LoadCredential=; it is never bind-mounted into the
                      container. A string rather than a path, so a Nix path
                      literal can't copy the key into the store.
                    '';
                    example = "/run/secrets/nixcfg-agent-app-key";
                  };
                  author = mkOption {
                    type = types.submodule {
                      options = {
                        name = mkOption { type = types.str; };
                        email = mkOption { type = types.str; };
                      };
                    };
                    description = ''
                      Git author for commits made in the container: the App's
                      bot account, so commits are attributed to it rather than
                      to the owner. The email is the bot's noreply address,
                      `<bot user id>+<slug>[bot]@users.noreply.github.com`.
                    '';
                    example = {
                      name = "my-app[bot]";
                      email = "12345+my-app[bot]@users.noreply.github.com";
                    };
                  };
                  tokenRequest = mkOption {
                    type = types.attrsOf types.anything;
                    default = { };
                    description = ''
                      JSON body of the access-token request. Empty asks for
                      every repository and permission the installation has;
                      `repositories` and `permissions` narrow each token.
                    '';
                    example = {
                      repositories = [ "nixcfg" ];
                      permissions = {
                        contents = "write";
                        pull_requests = "write";
                      };
                    };
                  };
                };
              }
            );
            default = null;
            description = ''
              GitHub App this instance gets short-lived tokens for. A broker
              on the host signs with the App's key, gets a one-hour
              installation token and returns it to each connection on
              /run/ghbroker/sock inside the container, reusing it until five
              minutes before it expires; only the agent uid may connect.
              `github-token` in the container prints one.

              null leaves this instance without a broker.
            '';
          };

          forgejo = mkOption {
            type = types.nullOr (
              types.submodule {
                options = {
                  url = mkOption {
                    type = types.str;
                    description = "Base URL of the Forgejo instance, without a trailing slash; git over HTTPS and tea use it.";
                    example = "https://forge.example.ts.net";
                  };
                  issuer = mkOption {
                    type = types.str;
                    description = "Issuer URL registered in the bot user's Authorized Integration; the broker puts it in each token's iss claim.";
                    example = "https://forge.example.ts.net/forge-issuer";
                  };
                  audience = mkOption {
                    type = types.str;
                    description = "Audience Forgejo generated for that Authorized Integration; the broker puts it in each token's aud claim.";
                  };
                  subject = mkOption {
                    type = types.str;
                    description = "Value of each token's sub claim, which the integration's claim rules match.";
                    example = "devbox";
                  };
                  keyFile = mkOption {
                    type = types.str;
                    description = ''
                      Host path to the issuer's private signing key as a JWK, typically
                      the decrypted path from sops-nix with its default root-only mode.
                      systemd hands it to the broker through LoadCredential=; it is
                      never bind-mounted into the container. Its public half must be in
                      the forge's mine.system.forgejo.issuerKeys.
                    '';
                    example = "/run/secrets/forge-issuer-key";
                  };
                };
              }
            );
            default = null;
            description = ''
              Forgejo Authorized Integration this instance gets short-lived tokens
              for. A broker on the host signs a one-hour JWT for the integration and
              returns it to each connection on /run/forgebroker/sock inside the
              container, reusing it until five minutes before it expires; only the
              agent uid may connect. `forgejo-token` in the container prints one, and
              git over HTTPS to `url` and `tea` use it.

              null leaves this instance without a Forgejo broker.
            '';
          };

          claude = mkOption {
            type = types.bool;
            default = true;
            description = ''
              Whether claude is installed in this instance. false leaves pi as
              its only agent, and claudeTokenFile must then be null.
            '';
          };

          autoStart = mkOption {
            type = types.bool;
            default = true;
            description = ''
              Whether the container starts at boot. false leaves it stopped
              until started by hand, with
              `sudo systemctl start container@<name>`.
            '';
          };

          uidBase = mkOption {
            type = types.nullOr types.ints.positive;
            default = null;
            description = ''
              First host uid of the container's own user namespace. Container
              root becomes this uid on the host and the agent becomes
              uidBase + 1500, so neither is privileged outside the container.
              Must be a multiple of 65536 and unique per instance.

              The tailscale state and broker socket directories are mounted
              with idmap, so they keep their host owners. Secrets live on
              sops-nix's ramfs, which cannot be idmapped: those read by the
              container's PID 1 must be owned by uidBase, and those read by
              the agent by uidBase + 1500.

              null keeps the container's uids identical to the host's.
            '';
            example = 655360;
          };

          paseoPasswordFile = mkOption {
            type = types.path;
            description = ''
              Path on the host to a file containing the paseo daemon password as
              an environment variable assignment, e.g.
              `PASEO_PASSWORD=<secret>`. Tailnet membership is not treated as
              sufficient authentication on its own: an ACL mistake or a single
              compromised tailnet device would otherwise mean a shell over every
              repo.

              Unlike githubTokenFile, this does NOT need to be readable by the
              container's agent uid: it is consumed via the paseo systemd unit's
              `EnvironmentFile=`, which PID 1 reads as root while building the
              unit's execution environment, before the process ever drops to
              `User=agent`. sops-nix's default (`mode = "0400"`, `owner = "root"`)
              is therefore sufficient - and preferable, since it keeps the secret
              out of reach of anything running as agent, including a compromised
              coding agent process. Typically the decrypted path from sops-nix.
            '';
            example = "/run/secrets/devbox-paseo-password";
          };

          tailnetHostname = mkOption {
            type = types.str;
            description = ''
              Fully-qualified tailnet name the container is served on. Used for
              paseo's Host-header allowlist, and it must match what the manual
              `tailscale serve` publishes - a mismatch causes 400 errors.
            '';
            example = "devbox.mist-gamma.ts.net";
          };

          signingKeyFile = mkOption {
            type = types.nullOr types.path;
            default = null;
            description = ''
              Path on the host to an unencrypted ed25519 SSH private key used
              to sign git commits inside the container. Typically the decrypted
              path from sops-nix.

              Must be mode 0400 owned by uid 1500. git signs by running
              `ssh-keygen -Y sign` as the agent, and OpenSSH ignores a private
              key it does not own or that a group or other bit can reach;
              sops-nix expresses that uid through its numeric `uid` option.

              No passphrase - nothing in the container can prompt for one.

              null leaves this instance unable to sign, and commit.gpgSign off
              with it: git refuses to commit at all when signing is on and the
              key is absent, so the key and the flag are set as one unit.
            '';
            example = "/run/secrets/devbox-signing-key";
          };

          claudeTokenFile = mkOption {
            type = types.nullOr types.path;
            default = null;
            description = ''
              Path on the host to a file containing only the token printed by
              `claude setup-token`, a long-lived subscription OAuth token, not
              an API key. Typically the decrypted path from sops-nix.

              Must be readable by uid 1500: the `claude` wrapper reads it as
              the agent at launch, so set `mode = "0400"` with `uid = 1500`
              - no host user has that uid (the container agent's pinned uid,
              chosen deliberately outside the host's uid range - see
              container.nix), so `owner` cannot name it at all. Same reasoning
              as signingKeyFile.

              null leaves this instance authenticating through `claude auth
              login` instead.
            '';
            example = "/run/secrets/devbox-claude-token";
          };

          environmentFile = mkOption {
            type = types.nullOr types.path;
            default = null;
            description = ''
              Path on the host to a file of `KEY=value` lines added to the paseo
              unit's environment, and so inherited by every agent paseo starts
              and every command those agents run. Typically the decrypted path
              from sops-nix.

              Consumed through `EnvironmentFile=`, like paseoPasswordFile, so
              sops-nix's default (`mode = "0400"`, `owner = "root"`) is sufficient.
            '';
            example = "/run/secrets/workbox-env";
          };

          hostAddress = mkOption {
            type = types.str;
            description = ''
              Host side of this container's veth pair. Required rather than
              derived: stating it puts every instance's addresses side by side
              in the host config, where a collision is visible.
            '';
            example = "192.168.100.26";
          };

          localAddress = mkOption {
            type = types.str;
            description = ''
              Container side of this container's veth pair. See hostAddress.
            '';
            example = "192.168.100.27";
          };
        };
      }
    );
  };

  config = mkIf (cfg != { }) {
    assertions =
      mapAttrsToList (name: box: {
        assertion = lib.hasInfix "." box.tailnetHostname;
        message = ''
          mine.system.devboxes.${name}.tailnetHostname
          ("${box.tailnetHostname}") must be a fully-qualified tailnet
          hostname (e.g. "devbox.mist-gamma.ts.net"), not a bare node name.
        '';
      }) cfg
      ++ mapAttrsToList (name: _: {
        assertion = builtins.stringLength name <= 12;
        message = ''
          mine.system.devboxes.${name}: instance names may be at most 12
          characters, because the veth interface "ve-${name}" must fit
          Linux's 15-character interface name limit.
        '';
      }) cfg
      ++ mapAttrsToList (name: box: {
        assertion = box.githubApp == null || (box.githubTokenFile == null && box.signingKeyFile == null);
        message = ''
          mine.system.devboxes.${name}: githubApp is set, so githubTokenFile and
          signingKeyFile must be null. The App's broker replaces the owner's
          PAT, and agents in a box with an App do not sign commits.
        '';
      }) cfg
      ++ mapAttrsToList (name: box: {
        assertion = box.uidBase == null || (lib.mod box.uidBase 65536 == 0 && box.uidBase >= 65536);
        message = "mine.system.devboxes.${name}.uidBase must be a multiple of 65536, at least 65536.";
      }) cfg
      ++ [
        {
          assertion = lib.length bases == lib.length (lib.unique bases);
          message = "mine.system.devboxes: two instances share a uidBase.";
        }
      ]
      ++ mapAttrsToList (name: box: {
        assertion = box.claude || box.claudeTokenFile == null;
        message = ''
          mine.system.devboxes.${name}: claudeTokenFile is set but claude is
          false.
        '';
      }) cfg;

    networking.nat = {
      enable = true;
      internalInterfaces = mapAttrsToList (name: _: "ve-${name}") cfg;
      externalInterface = config.mine.system.externalInterface;
    };

    systemd.tmpfiles.rules = lib.concatLists (
      mapAttrsToList (name: _: [
        "d /var/lib/tailscale-${name} 0700 root root -"
        "Z /var/lib/tailscale-${name} - root root -"
      ]) cfg
    );

    containers = mapAttrs (name: box: {
      privateNetwork = true;
      privateUsers = if box.uidBase == null then "no" else box.uidBase;
      extraFlags = lib.optionals (box.uidBase != null) (
        [
          "--private-users-ownership=auto"
          "--bind=/var/lib/tailscale-${name}:/var/lib/tailscale:idmap"
        ]
        ++ lib.optional (box.githubApp != null) "--bind=/run/ghbroker-${name}:/run/ghbroker:idmap"
        ++ lib.optional (box.forgejo != null) "--bind=/run/forgebroker-${name}:/run/forgebroker:idmap"
      );
      inherit (box) autoStart hostAddress localAddress;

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
        "/run/secrets/paseo-password" = {
          hostPath = box.paseoPasswordFile;
          isReadOnly = true;
        };
      }
      // lib.optionalAttrs (box.uidBase == null) {
        "/var/lib/tailscale" = {
          hostPath = "/var/lib/tailscale-${name}";
          isReadOnly = false;
        };
      }
      // lib.optionalAttrs (box.githubTokenFile != null) {
        "/run/secrets/github-token" = {
          hostPath = box.githubTokenFile;
          isReadOnly = true;
        };
      }
      // lib.optionalAttrs (box.githubApp != null && box.uidBase == null) {
        "/run/ghbroker" = {
          hostPath = "/run/ghbroker-${name}";
          isReadOnly = false;
        };
      }
      // lib.optionalAttrs (box.forgejo != null && box.uidBase == null) {
        "/run/forgebroker" = {
          hostPath = "/run/forgebroker-${name}";
          isReadOnly = false;
        };
      }
      // lib.optionalAttrs (box.signingKeyFile != null) {
        "/run/secrets/signing-key" = {
          hostPath = box.signingKeyFile;
          isReadOnly = true;
        };
      }
      // lib.optionalAttrs (box.environmentFile != null) {
        "/run/secrets/environment" = {
          hostPath = box.environmentFile;
          isReadOnly = true;
        };
      }
      // lib.optionalAttrs (box.claudeTokenFile != null) {
        "/run/secrets/claude-token" = {
          hostPath = box.claudeTokenFile;
          isReadOnly = true;
        };
      };

      config.imports = [
        (import ./container.nix {
          inherit inputs;
          inherit (box) tailnetHostname;
          signCommits = box.signingKeyFile != null && box.githubApp == null;
          hasEnvironmentFile = box.environmentFile != null;
          hasClaudeToken = box.claudeTokenFile != null;
          hasGithubToken = box.githubTokenFile != null;
          hasGithubBroker = box.githubApp != null;
          gitAuthor = if box.githubApp != null then box.githubApp.author else null;
          forgejoUrl = if box.forgejo != null then box.forgejo.url else null;
          withClaude = box.claude;
        })
      ];
    }) cfg;
  };
}
