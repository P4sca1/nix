{
  inputs,
  ...
}:
{
  perSystem =
    { pkgs, ... }:
    {
      # Noctalia v5 settings (TOML), exported from `noctalia config export full`
      # and adjusted (Tokyo Night Storm palette, dock auto-hide, niri template).
      # Validate with:
      #   NOCTALIA_CONFIG_HOME=$(nix build .#noctalia --print-out-paths) \
      #     $(nix build nixpkgs#noctalia --print-out-paths)/bin/noctalia config validate
      packages.noctalia = inputs.wrapper-modules.wrappers.noctalia.wrap {
        inherit pkgs;
        settings = (builtins.fromTOML (builtins.readFile ./noctalia.toml));
      };
    };
}
