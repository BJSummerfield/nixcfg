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
  boxes = filterAttrs (_: box: box.githubApp != null) config.mine.system.devboxes;

  mint = pkgs.writeShellApplication {
    name = "ghbroker-mint";
    runtimeInputs = with pkgs; [
      coreutils
      curl
      jq
      openssl
      util-linux
    ];
    text = builtins.readFile ./ghbroker-mint.sh;
  };
in
{
  config = mkIf (boxes != { }) {
    systemd.tmpfiles.rules = mapAttrsToList (
      name: box:
      let
        agent = toString ((if box.uidBase == null then 0 else box.uidBase) + 1500);
      in
      "d /run/ghbroker-${name} 0700 ${agent} ${agent} -"
    ) boxes;

    users.users = mapAttrs' (
      name: _:
      nameValuePair "ghbroker-${name}" {
        isSystemUser = true;
        group = "ghbroker-${name}";
      }
    ) boxes;
    users.groups = mapAttrs' (name: _: nameValuePair "ghbroker-${name}" { }) boxes;

    systemd.sockets = mapAttrs' (
      name: _:
      nameValuePair "ghbroker-${name}" {
        description = "GitHub token broker for ${name}";
        wantedBy = [ "sockets.target" ];
        socketConfig = {
          ListenStream = "/run/ghbroker-${name}/sock";
          Accept = true;
          SocketMode = "0666";
          DirectoryMode = "0700";
        };
      }
    ) boxes;

    systemd.services = mkMerge [
      (mapAttrs' (
        name: box:
        nameValuePair "ghbroker-${name}@" {
          description = "GitHub installation token for ${name}";
          environment = {
            APP_ID = box.githubApp.appId;
            INSTALLATION_ID = box.githubApp.installationId;
            TOKEN_REQUEST = builtins.toJSON box.githubApp.tokenRequest;
          };
          serviceConfig = {
            ExecStart = getExe mint;
            StandardInput = "socket";
            StandardOutput = "socket";
            StandardError = "journal";
            LoadCredential = "app-key:${box.githubApp.keyFile}";
            RuntimeMaxSec = 60;
            User = "ghbroker-${name}";
            Group = "ghbroker-${name}";
            RuntimeDirectory = "ghbroker-${name}-cache";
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
            RestrictAddressFamilies = [
              "AF_INET"
              "AF_INET6"
              "AF_UNIX"
            ];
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
          requires = [ "ghbroker-${name}.socket" ];
          after = [ "ghbroker-${name}.socket" ];
        }
      ) boxes)
    ];
  };
}
