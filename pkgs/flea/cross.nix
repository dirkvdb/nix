{ flea }:
let
  nativePkgs = import flea.inputs.nixpkgs {
    system = "x86_64-linux";
    overlays = [ (import flea.inputs.rust-overlay) ];
  };
  crossPkgs = nativePkgs.pkgsCross.aarch64-multiplatform;
  armPkgs = flea.inputs.nixpkgs.legacyPackages.aarch64-linux;
  inherit (crossPkgs) buildPackages stdenv;
  rustVersion = (nativePkgs.lib.importTOML (flea + "/rust-toolchain.toml")).toolchain.channel;
  rustToolchain = nativePkgs.rust-bin.stable.${rustVersion}.minimal.override {
    targets = [ stdenv.hostPlatform.rust.rustcTarget ];
  };
  buildTriple = builtins.replaceStrings [ "-" ] [ "_" ] stdenv.buildPlatform.rust.rustcTarget;
  nativePkgConfigPath = "${nativePkgs.zstd.dev}/lib/pkgconfig";
in
(crossPkgs.callPackage (flea + "/packaging/nix/package.nix") {
  rustPlatform = crossPkgs.makeRustPlatform {
    cargo = rustToolchain;
    rustc = rustToolchain;
  };
  installDesktopServices = false;
  inherit (buildPackages) makeWrapper pkg-config;
  # Upstream references these only in the installed wrappers and AirDrop service.
  inherit (armPkgs)
    hostapd
    iproute2
    iputils
    libnotify
    networkmanager
    openssl
    ;
  inherit (armPkgs)
    bubblewrap
    cairo
    diffutils
    expect
    ffmpeg-headless
    ffmpegthumbnailer
    fontconfig
    freetype
    glib
    gobject-introspection
    hicolor-icon-theme
    libGL
    libheif
    libjpeg_turbo
    libpng
    libwebp
    libx11
    libxcb
    libxkbcommon
    mpv-unwrapped
    poppler
    python3
    ripgrep
    shared-mime-info
    util-linux
    vulkan-loader
    wayland
    wl-clipboard
    xdg-utils
    ;
}).overrideAttrs
  (old: {
    strictDeps = true;
    doInstallCheck = false;
    nativeBuildInputs = old.nativeBuildInputs ++ [ nativePkgs.zstd ];
    # GPUI's build-time asset compression links zstd for the build machine.
    env = (old.env or { }) // {
      "CC_${buildTriple}" = "${nativePkgs.stdenv.cc}/bin/cc";
      "PKG_CONFIG_${buildTriple}" = "${nativePkgs.pkg-config}/bin/pkg-config";
      "PKG_CONFIG_PATH_${buildTriple}" = nativePkgConfigPath;
      "PKG_CONFIG_LIBDIR_${buildTriple}" = nativePkgConfigPath;
    };
  })
