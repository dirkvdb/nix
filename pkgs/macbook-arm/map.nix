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

  # Match upstream Map's Nixpkgs pin for the static pkgs-mod overlay.
  geoPkgs = import inputs.map.inputs.nixpkgs {
    localSystem = nativePkgs.stdenv.hostPlatform.system;
    crossSystem = armPkgs.stdenv.hostPlatform.system;
    overlays = [
      inputs.map.inputs.rust-overlay.overlays.default
      (inputs.map.inputs.pkgs-mod.lib.mkOverlay { static = true; })
    ];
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
  staticDeps = with geoPkgs; [
    pkg-mod-curl
    pkg-mod-libwebp
    pkg-mod-libpng
    pkg-mod-libjpeg
    pkg-mod-sqlite
    pkg-mod-openssl
    pkg-mod-zlib-compat
    pkg-mod-zstd
    pkg-mod-brotli
  ];
  targetPkgConfigPath = lib.makeSearchPath "lib/pkgconfig" (map lib.getDev staticDeps);
in
rustPlatform.buildRustPackage {
  inherit (upstream)
    pname
    version
    src
    cargoDeps
    postInstall
    dontUseCmakeConfigure
    ;

  strictDeps = true;
  doCheck = false;
  doInstallCheck = false;
  nativeBuildInputs = [
    buildPkgs.pkg-config
    buildPkgs.cmake
    (lib.getBin buildPkgs.sqlite)
    buildPkgs.makeWrapper
    nativePkgs.imagemagick
    nativePkgs.zstd
    nativePkgs.openssl
  ];
  buildInputs = [
    armPkgs.fontconfig.dev
    armPkgs.vulkan-headers
    armPkgs.zstd
  ]
  ++ runtimeDeps
  ++ (with geoPkgs; [
    pkg-mod-gdal
    pkg-mod-proj
  ])
  ++ staticDeps;

  # GUI dependencies propagate shared libraries with the same pkg-config names.
  # Prepend static metadata after setup hooks populate the target search path,
  # retaining the rest for GUI/GDAL probes and leaving native build scripts alone.
  preBuild = ''
    export PKG_CONFIG_PATH_${targetTriple}="${targetPkgConfigPath}:''${PKG_CONFIG_PATH:-}"
  '';

  # Build scripts also compile for the build machine.
  # Keep their compiler, bindgen headers and library metadata separate from ARM.
  env = {
    LIBCLANG_PATH = "${nativePkgs.llvmPackages.libclang.lib}/lib";
    "CC_${buildTriple}" = "${nativePkgs.stdenv.cc}/bin/cc";
    "CXX_${buildTriple}" = "${nativePkgs.stdenv.cc}/bin/c++";
    "CC_${targetTriple}" = "${crossPkgs.stdenv.cc}/bin/${crossPkgs.stdenv.cc.targetPrefix}cc";
    "CXX_${targetTriple}" = "${crossPkgs.stdenv.cc}/bin/${crossPkgs.stdenv.cc.targetPrefix}c++";
    "BINDGEN_EXTRA_CLANG_ARGS_${buildTriple}" = "-isystem ${lib.getDev nativePkgs.glibc}/include";
    "BINDGEN_EXTRA_CLANG_ARGS_${targetTriple}" = "-isystem ${lib.getDev armPkgs.glibc}/include";
    "PKG_CONFIG_${buildTriple}" = "${nativePkgs.pkg-config}/bin/pkg-config";
    "PKG_CONFIG_PATH_${buildTriple}" = nativePkgConfigPath;
    "PKG_CONFIG_LIBDIR_${buildTriple}" = nativePkgConfigPath;
  };

  postFixup = ''
    wrapProgram $out/bin/map \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeDeps}
  '';
}
