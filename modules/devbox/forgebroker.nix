{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    filterAttrs
    getExe
    mapAttrs'
    mapAttrsToList
    mkIf
    mkMerge
    nameValuePair
    ;
  boxes = filterAttrs (_: box: box.forgejo != null) config.mine.system.devboxes;

  mint = pkgs.writeShellApplication {
    name = "forgebroker-mint";
    runtimeInputs = with pkgs; [
      coreutils
      jq
      step-cli
      util-linux
    ];
    text = builtins.readFile ./forgebroker-mint.sh;
  };
in
{
  config = mkIf (boxes != { }) {
    systemd.tmpfiles.rules = mapAttrsToList (
      name: _: "d /run/forgebroker-${name} 0700 1500 1500 -"
    ) boxes;

    users.users = mapAttrs' (
      name: _:
      nameValuePair "forgebroker-${name}" {
        isSystemUser = true;
        group = "forgebroker-${name}";
      }
    ) boxes;
    users.groups = mapAttrs' (name: _: nameValuePair "forgebroker-${name}" { }) boxes;

    systemd.sockets = mapAttrs' (
      name: _:
      nameValuePair "forgebroker-${name}" {
        description = "Forgejo token broker for ${name}";
        wantedBy = [ "sockets.target" ];
        socketConfig = {
          ListenStream = "/run/forgebroker-${name}/sock";
          Accept = true;
          SocketMode = "0666";
          DirectoryMode = "0700";
        };
      }
    ) boxes;

    systemd.services = mkMerge [
      (mapAttrs' (
        name: box:
        nameValuePair "forgebroker-${name}@" {
          description = "Forgejo token for ${name}";
          environment = {
            ISSUER = box.forgejo.issuer;
            AUDIENCE = box.forgejo.audience;
            SUBJECT = box.forgejo.subject;
          };
          serviceConfig = {
            ExecStart = getExe mint;
            StandardInput = "socket";
            StandardOutput = "socket";
            StandardError = "journal";
            LoadCredential = "signing-key:${box.forgejo.keyFile}";
            RuntimeMaxSec = 60;
            User = "forgebroker-${name}";
            Group = "forgebroker-${name}";
            RuntimeDirectory = "forgebroker-${name}-cache";
            RuntimeDirectoryMode = "0700";
            RuntimeDirectoryPreserve = true;

            UMask = "0077";
            NoNewPrivileges = true;
            RemoveIPC = true;
            CapabilityBoundingSet = "";
            ProtectSystem = "strict";
            ProtectHome = true;
            PrivateTmp = true;
            PrivateDevices = true;
            ProtectProc = "invisible";
            ProcSubset = "pid";
            ProtectKernelTunables = true;
            ProtectKernelModules = true;
            ProtectKernelLogs = true;
            ProtectControlGroups = true;
            ProtectClock = true;
            ProtectHostname = true;
            RestrictNamespaces = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            LockPersonality = true;
            MemoryDenyWriteExecute = true;
            PrivateNetwork = true;
            RestrictAddressFamilies = [ "AF_UNIX" ];
            SystemCallArchitectures = "native";
            SystemCallFilter = [
              "@system-service"
              "~@privileged"
            ];
          };
        }
      ) boxes)
      (mapAttrs' (
        name: _:
        nameValuePair "container@${name}" {
          requires = [ "forgebroker-${name}.socket" ];
          after = [ "forgebroker-${name}.socket" ];
        }
      ) boxes)
    ];
  };
}
