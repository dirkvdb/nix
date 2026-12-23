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
  wl-clipboard,
  xdg-user-dirs,
}:
let
  tesseractForKiri = tesseract.override {
    enableLanguages = [
      "eng"
      "nld"
    ];
  };
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "kiri";
  version = "0.4.0";

  src = fetchFromGitHub {
    owner = "Moltenship";
    repo = "kiri";
    tag = "v${finalAttrs.version}";
    hash = "sha256-w0wjJLi2MYC3BF+Rh0WIH+x7Vqx6FG5t0+pNm2kcEKk=";
  };
  cargoHash = "sha256-u4O+WdlzPE0Ke4+nXgeF8U7SuZrAeOTyysJll15k3+0=";

  patches = [ ./wayland-copy.patch ];
  env.KIRI_WL_COPY = lib.getExe' wl-clipboard "wl-copy";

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
})
