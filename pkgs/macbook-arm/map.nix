{
  inputs,
  nativePkgs,
  armPkgs,
  crossPkgs,
}:
let
  inherit (nativePkgs) lib;
  buildPkgs = crossPkgs.buildPackages;
  upstream = inputs.map.packages.${nativePkgs.stdenv.hostPlatform.system}.default;
  # Match upstream Map's Rust pin so gpui-fast can use std::mem::DropGuard.
  rustPkgs = nativePkgs.extend inputs.map.inputs.rust-overlay.overlays.default;
  rustToolchain = rustPkgs.rust-bin.stable."1.100.1".minimal.override {
    targets = [ crossPkgs.stdenv.hostPlatform.rust.rustcTarget ];
  };
  rustPlatform = crossPkgs.makeRustPlatform {
    cargo = rustToolchain;
    rustc = rustToolchain;
  };

  runtimeDeps = with armPkgs; [
    fontconfig
    libxcb
    libxkbcommon
    wayland
    vulkan-loader
    libglvnd
  ];
  buildTriple =
    builtins.replaceStrings [ "-" ] [ "_" ]
      crossPkgs.stdenv.buildPlatform.rust.rustcTarget;
  targetTriple =
    builtins.replaceStrings [ "-" ] [ "_" ]
      crossPkgs.stdenv.hostPlatform.rust.rustcTarget;
  nativePkgConfigPath = lib.makeSearchPath "lib/pkgconfig" [
    (lib.getDev nativePkgs.zstd)
    (lib.getDev nativePkgs.openssl)
  ];

in
rustPlatform.buildRustPackage {
  inherit (upstream)
    pname
    version
    src
    cargoDeps
    postInstall
    ;

  strictDeps = true;
  doCheck = false;
  doInstallCheck = false;
  nativeBuildInputs = [
    buildPkgs.pkg-config
    buildPkgs.makeWrapper
    nativePkgs.imagemagick
    nativePkgs.zstd
    nativePkgs.openssl
  ];
  buildInputs = [
    armPkgs.fontconfig.dev
    armPkgs.sqlite
    armPkgs.vulkan-headers
    armPkgs.zstd
  ]
  ++ runtimeDeps;

  # Keep native build scripts' compiler and pkg-config metadata separate from ARM.
  env = {
    LIBSQLITE3_SYS_USE_PKG_CONFIG = "1";
    "CC_${buildTriple}" = "${nativePkgs.stdenv.cc}/bin/cc";
    "CXX_${buildTriple}" = "${nativePkgs.stdenv.cc}/bin/c++";
    "CC_${targetTriple}" = "${crossPkgs.stdenv.cc}/bin/${crossPkgs.stdenv.cc.targetPrefix}cc";
    "CXX_${targetTriple}" = "${crossPkgs.stdenv.cc}/bin/${crossPkgs.stdenv.cc.targetPrefix}c++";

    "PKG_CONFIG_${buildTriple}" = "${nativePkgs.pkg-config}/bin/pkg-config";
    "PKG_CONFIG_PATH_${buildTriple}" = nativePkgConfigPath;
    "PKG_CONFIG_LIBDIR_${buildTriple}" = nativePkgConfigPath;
  };

  postFixup = ''
    wrapProgram $out/bin/map \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeDeps}
  '';
}
