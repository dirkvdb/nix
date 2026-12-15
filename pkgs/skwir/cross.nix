{ skwir }:
let
  nativePkgs = import skwir.inputs.nixpkgs {
    system = "x86_64-linux";
    overlays = [ skwir.inputs.rust-overlay.overlays.default ];
  };
  inherit (nativePkgs) lib;
  crossPkgs = nativePkgs.pkgsCross.aarch64-multiplatform;
  inherit (crossPkgs) buildPackages stdenv;
  rustVersion = (lib.importTOML (skwir + "/rust-toolchain.toml")).toolchain.channel;
  rustToolchain = nativePkgs.rust-bin.stable.${rustVersion}.minimal.override {
    targets = [ stdenv.hostPlatform.rust.rustcTarget ];
  };
  rustPlatform = crossPkgs.makeRustPlatform {
    cargo = rustToolchain;
    rustc = rustToolchain;
  };
  buildTriple = builtins.replaceStrings [ "-" ] [ "_" ] stdenv.buildPlatform.rust.rustcTarget;
  nativePkgConfigPath = lib.makeSearchPath "lib/pkgconfig" [ (lib.getDev nativePkgs.zstd) ];
  withMediaPlugins = import ./media-plugins.nix {
    inherit skwir;
    inherit (stdenv.hostPlatform) system;
  };
in
# Keep the upstream ARM runtime libraries, but run Rust and the packaging tools on x86_64.
withMediaPlugins (
  (skwir.packages.aarch64-linux.default.override {
    inherit stdenv rustPlatform;
    inherit (buildPackages)
      cmake
      gettext
      makeWrapper
      pkg-config
      python3
      ;
    inherit (nativePkgs) fetchurl;
  }).overrideAttrs
    (old: {
      nativeBuildInputs = old.nativeBuildInputs ++ [ nativePkgs.zstd ];
      # GPUI's build-time asset compression also links zstd on the build machine.
      env = old.env // {
        "CC_${buildTriple}" = "${nativePkgs.stdenv.cc}/bin/cc";
        "PKG_CONFIG_${buildTriple}" = "${nativePkgs.pkg-config}/bin/pkg-config";
        "PKG_CONFIG_PATH_${buildTriple}" = nativePkgConfigPath;
        "PKG_CONFIG_LIBDIR_${buildTriple}" = nativePkgConfigPath;
      };
    })
)
