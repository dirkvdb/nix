{
  lib,
  stdenv,
  zed-editor,
  fetchFromGitHub,
  rustPlatform,
}:
let
  zedPinnedVersion = "1.33.0";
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
    # Render ```mermaid blocks in notebook Markdown cells and Jupyter Markdown outputs.
    ../../modules/home/apps/zed/repl-mermaid-diagrams.patch
  ];
  # GPUI is a git dependency; patch the writable copy prepared by the Cargo setup hook.
  postPatch = (old.postPatch or "") + ''
    patch --batch --forward --fuzz=0 -p1 \
      --directory "$cargoDepsCopy"/source-git-*/gpui_linux-* \
      --input ${../../modules/home/apps/zed/wayland-kinetic-scroll.patch}
  '';
  src = fetchFromGitHub {
    owner = "zed-industries";
    repo = "zed";
    tag = "v${version}";
    hash = "sha256-/bZjcpmOZG18KfIeGY0tcJ1RBvnbWj3vofp3HKMAEQA=";
  };
  cargoDeps = rustPlatform.fetchCargoVendor {
    inherit src;
    name = "${old.pname}-${version}";
    hash = "sha256-RX4r3PquHxSF7DiXTyKcz2YNpfAYG8CZ2OIl6PKe/Mg=";
  };
  env =
    (old.env or { })
    // lib.optionalAttrs stdenv.hostPlatform.isx86_64 {
      NIX_CFLAGS_COMPILE = "-march=x86-64-v3";
    };
})
