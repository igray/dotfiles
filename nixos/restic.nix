{ config, pkgs, vars, ...}:

let
  localServer = "192.168.86.10";
  localServerUser = "igray";
  workSftpCommand = "sftp.command='ssh ${localServerUser}@${localServer} -i /home/${vars.username}/.ssh/restic -s sftp'";
  healthchecks = {
    nightly = "https://hc-ping.com/bd8d44e8-ce1d-4129-b33b-c4033110d3ba";
    work = "https://hc-ping.com/82f3ed12-5e50-42fa-9958-b53255c18202";
  };
in
# backupCleanupCommand runs as ExecStopPost, where systemd sets EXIT_STATUS; healthchecks.io treats a non-zero suffix as a failure.
{
  sops.secrets = {
    "restic/nightly-password".sopsFile = ../secrets/laptop.yaml;
    "restic/nightly-env".sopsFile = ../secrets/laptop.yaml;
    "restic/work-password" = {
      sopsFile = ../secrets/laptop.yaml;
      owner = vars.username;
    };
  };

  environment.systemPackages = with pkgs; [
    restic
  ];
  services = {
    restic = {
      backups = {
        nightly = {
          passwordFile = config.sops.secrets."restic/nightly-password".path;
          environmentFile = config.sops.secrets."restic/nightly-env".path;
          repository = "s3:s3.amazonaws.com/resticlaptop";
          initialize = true;
          paths = [
            "/home/${vars.username}"
          ];
          exclude = [
            "node_modules"
            ".cache"
            ".config/Slack/**/Cache*"
            "/home/${vars.username}/Work/cp/cpsecrets"
          ];
          timerConfig = {
            OnCalendar = "12:00";
            RandomizedDelaySec = "1h";
            Persistent = true;
          };
          pruneOpts = [
            "--keep-daily 7"
            "--keep-weekly 5"
            "--keep-monthly 3"
          ];
          checkOpts = [
            "--with-cache"
          ];
          backupPrepareCommand = ''
            ${pkgs.curl}/bin/curl -fsS -m 10 --retry 5 ${healthchecks.nightly}/start
            ${pkgs.restic}/bin/restic unlock || true
          '';
          backupCleanupCommand = ''
            ${pkgs.curl}/bin/curl -fsS -m 10 --retry 5 ${healthchecks.nightly}/''${EXIT_STATUS:-1}
          '';
        };
        work = {
          passwordFile = config.sops.secrets."restic/work-password".path;
          repository = "sftp:${localServerUser}@${localServer}:/media/backup/restic";
          extraOptions = [ workSftpCommand ];
          initialize = true;
          user = vars.username;
          paths = [
            "/home/${localServerUser}/Work"
          ];
          exclude = [
            "node_modules"
          ];
          timerConfig = {
            OnCalendar = "Hourly";
            RandomizedDelaySec = "10m";
            Persistent = true;
          };
          pruneOpts = [
            "--keep-hourly 12"
            "--keep-daily 7"
            "--keep-weekly 5"
            "--keep-monthly 3"
          ];
          checkOpts = [
            "--with-cache"
          ];
          backupPrepareCommand = ''
            ${pkgs.curl}/bin/curl -fsS -m 10 --retry 5 ${healthchecks.work}/start
            ${pkgs.restic}/bin/restic -o ${workSftpCommand} unlock || true
          '';
          backupCleanupCommand = ''
            ${pkgs.curl}/bin/curl -fsS -m 10 --retry 5 ${healthchecks.work}/''${EXIT_STATUS:-1}
          '';
        };
      };
    };
  };
}
