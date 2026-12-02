{ config, pkgs, ... }:
let
  watch = pkgs.writeShellApplication {
    name = "pr-review-watch";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gawk
      pkgs.gh
      pkgs.git
      pkgs.herdr-core
      pkgs.herdr-desktop
      pkgs.jq
      config.programs.worktrunk.package
    ];
    excludeShellChecks = [ "SC2016" ];
    text = builtins.readFile ./pr-review-watch.sh;
  };
in
{
  home.packages = [ watch ];

  systemd.user.services.pr-review-watch = {
    Unit.Description = "Start Claude sessions for newly reviewed ATS pull requests";
    Service = {
      Type = "oneshot";
      ExecStart = "${watch}/bin/pr-review-watch";
    };
  };

  systemd.user.timers.pr-review-watch = {
    Unit.Description = "Check for newly reviewed ATS pull requests";
    Timer = {
      OnCalendar = "*:0/10";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
