{
  flake.modules.darwin.optimise-store = _: {
    nix.optimise.automatic = true;
  };

  flake.modules.nixos.optimise-store = _: {
    nix.settings.auto-optimise-store = true;
  };
}
