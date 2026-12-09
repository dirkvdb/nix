{
  lib,
  stdenv,
  zed-editor,
  fetchFromGitHub,
  rustPlatform,
}:
let
  zedPinnedVersion = "1.32.0";
  # Newer nixpkgs take `rustPackages_1_100` instead of `rustPlatform`.
  zedArgs = lib.functionArgs zed-editor.override;
  rustOverride =
    if zedArgs ? rustPackages_1_100 then
      { rustPackages_1_100 = { inherit rustPlatform; }; }
    else
      { inherit rustPlatform; };
in
(zed-editor.override rustOverride).overrideAttrs (old: rec {
  version = zedPinnedVersion;
  doCheck = false;
  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  patches = (old.patches or [ ]) ++ [
    ../../modules/home/apps/zed/wayland-kinetic-scroll.patch
    # Render ```mermaid blocks in notebook Markdown cells and Jupyter Markdown outputs.
    ../../modules/home/apps/zed/repl-mermaid-diagrams.patch
  ];
  src = fetchFromGitHub {
    owner = "zed-industries";
    repo = "zed";
    tag = "v${version}";
    hash = "sha256-qE0c3XmFmE1HZdWqkMZG3AYCSdBaevOcGfd5xtK7lx4=";
  };
  cargoDeps = rustPlatform.fetchCargoVendor {
    inherit src;
    name = "${old.pname}-${version}";
    hash = "sha256-hUQpODR8jx4zdh/ThjywGYwnkZ229TNIpuXRwuIRNwU=";
  };
  env =
    (old.env or { })
    // lib.optionalAttrs stdenv.hostPlatform.isx86_64 {
      NIX_CFLAGS_COMPILE = "-march=x86-64-v3";
    };
})
