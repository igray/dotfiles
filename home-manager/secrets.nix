{
  config,
  lib,
  pkgs,
  ...
}:
let
  tokenPath = config.sops.secrets."github/careerplug-npm-token".path;

  setNpmToken = pkgs.writeShellScript "set-npm-token" ''
    if [ ! -r "${tokenPath}" ]; then
      echo "npm token not decrypted yet; run the switch again" >&2
      exit 0
    fi
    ${lib.getExe' pkgs.nodejs "npm"} config set --location=user \
      "//npm.pkg.github.com/:_authToken=$(cat "${tokenPath}")"
  '';
in
{
  sops = {
    secrets = {
      "github/careerplug-npm-token" = { };
      "aws/careerplug-access-key" = { };
      "aws/careerplug-access-secret" = { };
    };
    templates."aws-credentials" = {
      path = "${config.home.homeDirectory}/.aws/credentials";
      content = ''
        [careerplug]
        aws_access_key_id = ${config.sops.placeholder."aws/careerplug-access-key"}
        aws_secret_access_key = ${config.sops.placeholder."aws/careerplug-access-secret"}
      '';
    };
  };

  home.activation.npmToken = lib.hm.dag.entryAfter [ "sops-nix" "reloadSystemd" ] ''
    run ${setNpmToken}
  '';
}
