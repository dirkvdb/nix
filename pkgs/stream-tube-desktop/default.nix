{
  lib,
  pkgs,
  targetPkgs ? pkgs,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  cmake,
  makeWrapper,
  writeText,
}:
let
  themeFamily = builtins.fromJSON (builtins.readFile ../../configs/themes/charcoal-grove.json);
  theme = writeText "streamtube-charcoal-grove.json" (
    builtins.toJSON (import ../../configs/themes/zed-to-gpui-kit.nix themeFamily)
  );
  graphicsLibraries = with targetPkgs; [
    wayland
    libxkbcommon
    libx11
    libxcb
    libxcursor
    libxrandr
    libxi
    vulkan-loader
  ];
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "stream-tube-desktop";
  version = "1.2.0";

  src = fetchFromGitHub {
    owner = "Avaneesh-Inamdar";
    repo = "Stream-Tube-Desktop";
    tag = "v${finalAttrs.version}";
    hash = "sha256-i/chApd13XC+uAWy6owJ858miCLue8FGymC7iZ8NpOk=";
  };
  cargoHash = "sha256-/YHO2XmSGPwC4SlOhtqu8Owdrny7VJMVSLcIiQsrNoM=";

  nativeBuildInputs = [
    pkg-config
    cmake
    rustPlatform.bindgenHook
    makeWrapper
  ];
  buildInputs =
    graphicsLibraries
    ++ (with targetPkgs; [
      fontconfig
      freetype
      openssl
      zstd
      sqlite
    ]);

  doCheck = false;

  patches = [
    ./charcoal-grove.patch
    ./pip-app-id.patch
  ];

  postPatch = ''
    cp ${theme} src/ui/charcoal-grove.json
  '';

  postInstall = ''
    install -Dm644 packaging/linux/streamtube.desktop -t "$out/share/applications"
    install -Dm644 packaging/linux/io.github.avaneesh_inamdar.StreamTube.metainfo.xml -t "$out/share/metainfo"
    install -Dm644 assets/logo.png "$out/share/icons/hicolor/256x256/apps/streamtube.png"
    install -Dm644 assets/logo.svg "$out/share/icons/hicolor/scalable/apps/streamtube.svg"

    wrapProgram "$out/bin/streamtube" \
      --prefix LD_LIBRARY_PATH : "${
        lib.makeLibraryPath (
          graphicsLibraries
          ++ (with targetPkgs; [
            mpv-unwrapped
            libglvnd
          ])
        )
      }" \
      --prefix PATH : "${
        lib.makeBinPath (
          with targetPkgs;
          [
            yt-dlp
            ffmpeg-headless
          ]
        )
      }"
  '';

  meta = {
    description = "YouTube desktop client with SponsorBlock, DeArrow, and local subscriptions";
    homepage = "https://github.com/Avaneesh-Inamdar/Stream-Tube-Desktop";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "streamtube";
  };
})
