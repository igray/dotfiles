{
  config,
  lib,
  pkgs,
  ...
}:
let
  proxyTo =
    {
      port,
      maxBodySize ? "20M",
    }:
    {
      forceSSL = true;
      enableACME = true;
      extraConfig = ''
        client_max_body_size ${maxBodySize};
        add_header X-Frame-Options "SAMEORIGIN";
        add_header X-Content-Type-Options "nosniff";
      '';
      locations."/" = {
        proxyPass = "http://127.0.0.1:${toString port}";
        proxyWebsockets = true;
        extraConfig = "proxy_buffering off;";
      };
    };
in
{
  security.acme = {
    acceptTerms = true;
    defaults.email = "igray78756@gmail.com";
    defaults.keyType = "ec384";
  };

  services.nginx = {
    enable = true;
    recommendedProxySettings = true;
    recommendedTlsSettings = true;
    sslProtocols = "TLSv1.3";
    recommendedGzipSettings = true;
    recommendedOptimisation = true;

    virtualHosts = {
      # Without a default, unknown hostnames and bare-IP requests land on
      # whichever vhost sorts first.
      "_" = {
        default = true;
        rejectSSL = true;
        locations."/".return = "444";
      };
      "aiostreams.igster.org" = proxyTo { port = 8090; };
      "medialists.igster.org" = proxyTo { port = 8000; };
      "music.igster.org" = proxyTo { port = config.services.navidrome.settings.Port; };
      # Immich's recommended limit; phone backups upload whole videos.
      "photos.igster.org" = proxyTo {
        port = 2283;
        maxBodySize = "50000M";
      };
      "video.igster.org" = proxyTo { port = 8096; };
    };
  };

  services.fail2ban.jails.nginx-probe = {
    filter.Definition = {
      failregex = lib.concatStringsSep "\n  " [
        ''^<HOST> \S+ \S+ \[\] "(?:GET|HEAD|POST) [^"]*(?:/\.(?!well-known/)|/wp-|/cgi-bin/|/phpmyadmin|/phpinfo)[^"]*" (?:403|404) ''
        ''^<HOST> \S+ \S+ \[\] "[^"]*" 444 ''
      ];
      datepattern = ''^[^\[]*\[({DATE})'';
    };
    settings = {
      backend = "auto";
      logpath = "/var/log/nginx/access.log";
      port = "http,https";
      maxretry = 10;
      findtime = 600;
    };
  };
}
