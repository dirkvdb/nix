{
  lib,
  rustPlatform,
  fetchFromGitHub,
  copyDesktopItems,
  makeDesktopItem,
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
rustPlatform.buildRustPackage {
  pname = "kiri";
  version = "0.4.0-unstable-2026-12-23";

  src = fetchFromGitHub {
    owner = "Moltenship";
    repo = "kiri";
    # Return to release tags once a release includes the Wayland clipboard fix (PR #18).
    rev = "e8d7f7435ec9a99cc40dc0e007b05900e45721b7";
    hash = "sha256-P0cA/5O8V0MNqUxe6sk4L8rBQ8Il1hnHt3EnWL4/g1g=";
  };
  cargoHash = "sha256-j5z2OhkbLKh1nkM4plGJHfzUd6TMRCI2mWsB6bTDZ5Y=";

  nativeBuildInputs = [
    copyDesktopItems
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

  postPatch = ''
    # The Nix store owns the executable and desktop entry, not Kiri's updater.
    substituteInPlace src/main.rs \
      --replace-fail '            linux::install_menu_entry();' "" \
      --replace-fail '            update::start(cx);' ""

    substituteInPlace src/linux.rs \
      --replace-fail 'Command::new("xdg-user-dir")' 'Command::new("${lib.getExe xdg-user-dirs}")'
    substituteInPlace src/linux/ocr.rs \
      --replace-fail 'Command::new("tesseract")' 'Command::new("${lib.getExe tesseractForKiri}")'
  '';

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
