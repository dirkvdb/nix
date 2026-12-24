{
  lib,
  rustPlatform,
  fetchFromGitHub,
  copyDesktopItems,
  makeDesktopItem,
  makeWrapper,
  pkg-config,
  nasm,
  patchelf,
  fontconfig,
  freetype,
  libxcb,
  libxkbcommon,
  wayland,
  vulkan-loader,
  tesseract,
  tesseractWithLanguages ? enableLanguages: tesseract.override { inherit enableLanguages; },
  xdg-user-dirs,
}:
let
  tesseractForKiri = tesseractWithLanguages [
    "eng"
    "nld"
  ];
in
rustPlatform.buildRustPackage rec {
  pname = "kiri";
  version = "0.4.1";

  src = fetchFromGitHub {
    owner = "Moltenship";
    repo = "kiri";
    tag = "v${version}";
    hash = "sha256-WtTEwRabPQYP9nA2zcC07gu17FbAiVqW42KyMEfl6nc=";
  };
  cargoHash = "sha256-pHRHLn13UUzJy6BcUrCWsCL1S8evre/DjreSLr3Jf4Q=";

  nativeBuildInputs = [
    copyDesktopItems
    makeWrapper
    pkg-config
    nasm
    patchelf
  ];
  buildInputs = [
    fontconfig
    freetype
    libxcb
    libxkbcommon
    wayland
  ];

  desktopItems = [
    (makeDesktopItem {
      name = "sh.kiri.Kiri";
      desktopName = "Kiri";
      comment = "Capture and annotate a screenshot";
      exec = "kiri --capture area --once --then edit";
      icon = "sh.kiri.Kiri";
      categories = [
        "Graphics"
        "Utility"
      ];
    })
  ];

  postPatch = ''
    # The target directory disables self-updates; still use the installed settings path.
    substituteInPlace src/settings.rs \
      --replace-fail 'if dev() { "kiri-dev" } else { "kiri" }' '"kiri"'
  '';

  postInstall = ''
    install -Dm644 src/icon.png "$out/share/icons/hicolor/512x512/apps/sh.kiri.Kiri.png"
  '';

  postFixup = ''
    # GPUI loads Wayland and Vulkan libraries at runtime.
    patchelf --add-rpath '${
      lib.makeLibraryPath [
        wayland
        vulkan-loader
      ]
    }' "$out/bin/kiri"

    # Kiri skips self-updates and menu registration for binaries under a Cargo target directory.
    mkdir -p "$out/libexec/target"
    mv "$out/bin/kiri" "$out/libexec/target/kiri"
    makeWrapper "$out/libexec/target/kiri" "$out/bin/kiri" \
      --prefix PATH : ${
        lib.makeBinPath [
          tesseractForKiri
          xdg-user-dirs
        ]
      }
  '';

  meta = {
    description = "Screenshot capture and annotation tool";
    homepage = "https://github.com/Moltenship/kiri";
    license = lib.licenses.mit;
    mainProgram = "kiri";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
}
