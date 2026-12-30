{ pkgs, ... }:
{
  programs.ov.enable = true;

  xdg.configFile."ov/config.yaml".source = "${pkgs.ov}/share/ov-${pkgs.ov.version}/less-config.yaml";

  home.sessionVariables = {
    PAGER = "ov -F";
    # systemd tools ignore PAGER unless this is set; "0" because ov has no secure mode.
    SYSTEMD_PAGERSECURE = "0";
  };
}
