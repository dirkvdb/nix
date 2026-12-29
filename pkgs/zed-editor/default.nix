{
  lib,
  stdenv,
  zed-editor,
  fetchFromGitHub,
  rustPlatform,
}:
let
  zedPinnedVersion = "1.34.0";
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
    ../../modules/features/apps/zed/repl-mermaid-diagrams.patch
  ];
  # GPUI is a git dependency; patch the writable copy prepared by the Cargo setup hook.
  postPatch = (old.postPatch or "") + ''
    gpuiLinuxDirs=("$cargoDepsCopy"/source-git-*/gpui_platform_linux-*)
    if [ "''${#gpuiLinuxDirs[@]}" -ne 1 ] || [ ! -d "''${gpuiLinuxDirs[0]}" ]; then
      echo "Expected exactly one vendored gpui_platform_linux crate for the Wayland scroll patch" >&2
      exit 1
    fi
    patch --batch --forward --fuzz=0 -p1 \
      --directory "''${gpuiLinuxDirs[0]}" \
      --input ${../../modules/features/apps/zed/wayland-kinetic-scroll.patch}
  '';
  src = fetchFromGitHub {
    owner = "zed-industries";
    repo = "zed";
    tag = "v${version}";
    hash = "sha256-JYXz52I8YY6Aqenm53bQ5NsddyFFX0iZ+4N+ky4h2OM=";
  };
  cargoDeps = rustPlatform.fetchCargoVendor {
    inherit src;
    name = "${old.pname}-${version}";
    hash = "sha256-l6Q+mOmzP8OLXM/hM9sLBmPTg15o0VVmFrRIVMbGNEw=";
  };
  env =
    (old.env or { })
    // lib.optionalAttrs stdenv.hostPlatform.isx86_64 {
      NIX_CFLAGS_COMPILE = "-march=x86-64-v3";
    };
})
