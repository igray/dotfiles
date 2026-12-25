{
  services.immich = {
    enable = true;
    host = "";
    mediaLocation = "/media/media/photos";
    machine-learning.environment.MACHINE_LEARNING_MODEL_REVISION = "v2";
  };
  systemd.services.immich-server.unitConfig.RequiresMountsFor = [ "/media/media" ];
}
