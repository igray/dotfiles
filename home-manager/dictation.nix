{ inputs, pkgs, ... }:
let
  voxtypePackages = inputs.voxtype.packages.${pkgs.stdenv.hostPlatform.system};
  voxtype = voxtypePackages.vulkan;

  parakeetModel = pkgs.fetchurl {
    url = "https://models.voxtype.io/parakeet/parakeet-ultra-q8_0-a1539be1b849ea7463b88343e5277b373d0c4ea9/parakeet-ultra-Q8_0.gguf";
    sha256 = "007a59761e9258779f189df396b50d12b83bb5b79e66df4b955c230d2f2a0a59";
  };
in
{
  home.packages = [
    voxtype
    voxtypePackages.osd-gtk4
    voxtypePackages.meetings-gtk4
  ];

  xdg.configFile."voxtype/config.toml".text = ''
    engine = "parakeet"
    state_file = "auto"

    [hotkey]
    enabled = false

    [audio]
    device = "default"
    sample_rate = 16000
    max_duration_secs = 120
    pause_media = true

    [parakeet]
    model = "${parakeetModel}"
    gguf_backend = "vulkan"
    on_demand_loading = false

    [vad]
    enabled = true
    backend = "energy"
    threshold = 0.5

    [osd]
    frontend = "gtk4"

    [output]
    mode = "type"
    # In 2.0.0, true sends Ctrl+V to the focused window when typing fails (voxtype #1308).
    fallback_to_clipboard = false
    type_delay_ms = 0

    [meeting]
    enabled = true
    retain_audio = true
    view = "gtk4"
  '';

  systemd.user.services.voxtype = {
    Unit = {
      Description = "Voxtype push-to-talk dictation daemon";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };

    Service = {
      ExecStart = "${voxtype}/bin/voxtype daemon";
      Restart = "on-failure";
      RestartSec = 3;
    };

    Install.WantedBy = [ "graphical-session.target" ];
  };
}
