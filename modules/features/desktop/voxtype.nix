{
  flake.modules.generic.voxtype =
    {
      lib,
      config,
      pkgs,
      mkHome,
      ...
    }:
    let
      inherit (config.local) user;
      cfg = config.local.apps.voxtype;
      mkUserHome = mkHome user.name;
      isLinux = pkgs.stdenv.hostPlatform.isLinux;
      isDesktop = config.local.desktop.enable or false;
      isHeadless = config.local.headless or false;
      isHyprlandEnabled = config.local.desktop.hyprland.enable or false;

      # The native waveform overlay creates its window on incoming audio frames
      # and tears it down when idle. Keep Vulkan enabled for whisper.cpp.
      voxtypeWithOsd = (pkgs.voxtype.override { vulkanSupport = true; }).overrideAttrs (old: {
        # NB: `rustPlatform.buildRustPackage`'s `buildFeatures` argument is only
        # read while constructing the derivation; by the time `overrideAttrs`
        # runs, the cargo flags it produces are already baked into the
        # `cargoBuildFeatures`/`cargoCheckFeatures` derivation attributes, which
        # is what the `cargoBuildHook`/`cargoCheckHook` actually read. Those are
        # the attributes we need to extend here.
        cargoBuildFeatures = (old.cargoBuildFeatures or [ ]) ++ [ "osd-native" ];
        cargoCheckFeatures = (old.cargoCheckFeatures or [ ]) ++ [ "osd-native" ];
        buildInputs = (old.buildInputs or [ ]) ++ [
          pkgs.libxkbcommon
          pkgs.wayland
        ];
        postInstall = old.postInstall + ''
          # The native frontend opens Wayland and the graphics loaders dynamically.
          wrapProgram "$out/bin/voxtype-osd-native" \
            --prefix LD_LIBRARY_PATH : ${
              lib.makeLibraryPath [
                pkgs.libglvnd
                pkgs.libxkbcommon
                pkgs.vulkan-loader
                pkgs.wayland
              ]
            }
        '';
      });
    in
    {
      options.local.apps.voxtype = {
        enable = lib.mkEnableOption "Voxtype voice dictation with a floating waveform OSD";
      };

      config =
        lib.mkIf (cfg.enable && isLinux && isDesktop && !isHeadless && isHyprlandEnabled)
          (mkUserHome {
            services.voxtype = {
              enable = true;
              package = voxtypeWithOsd;
              loadModels = [ "base.en" ];

              settings = {
                # Compositor keybinding (SUPER + ALT + X, see
                # ./hyprland/_helpers/bindings.nix) drives recording via
                # `voxtype record toggle` instead of the built-in evdev hotkey, so
                # no membership in the `input` group is required.
                hotkey.enabled = false;
                state_file = "auto";

                whisper.model = "base.en";

                # Voxtype supervises the overlay itself.
                osd.frontend = "native";
                osd.position = "bottom-center";
                osd.margin_px = 120;

                output.notification.on_transcription = true;
              };
            };
          });
    };
}
