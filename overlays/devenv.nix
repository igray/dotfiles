# nixos-unstable builds devenv's Nix 2.35 fork against libgit2 2.0, which it doesn't support.
# Drop this overlay once nixos-unstable contains nixpkgs commit 8ce2e12339.
[
  (_final: prev: {
    devenv = prev.devenv.override {
      nixVersions = prev.nixVersions // {
        nixComponents_git = prev.nixVersions.nixComponents_2_35;
      };
    };
  })
]
