{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.local.apps.prusa-slicer;
  user = config.local.user;

  # GStreamer plugins required by WebKit2GTK (used for OAuth login WebView).
  # Without gst-plugins-base the "appsink" element is missing, which causes
  # WebKit2GTK to log errors and can prevent the OAuth page from loading.
  gstPluginPath = pkgs.lib.makeSearchPath "lib/gstreamer-1.0" (
    with pkgs.gst_all_1;
    [
      gst-plugins-base
      gst-plugins-good
      gst-plugins-bad
    ]
  );

  # Patch PrusaSlicer to call store.Delete(service) before store.Save() so that
  # a single canonical entry always exists in the secret store. Without this,
  # every OAuth login creates a new KeePassXC entry (the "user" attribute is the
  # shared_session_key which changes each session), and Load() may return a stale
  # empty-token entry on the next launch, forcing re-login every time.
  # Backport of wxWidgets bb460779 ("Fix wxGLCanvas protocol error after scale
  # change under Wayland", wxWidgets#27335) to 3.2.x. Without it, PrusaSlicer
  # crashes at launch on fractionally scaled outputs under Hyprland with
  # "buffer size is not an integer multiple of the buffer scale" (Error 71):
  # the GL canvas got the new buffer scale while EGL still presented a back
  # buffer allocated for the old one. Drop once nixpkgs' wxwidgets_3_2 has it.
  # Only used for PrusaSlicer, so other wxWidgets apps keep the cached build.
  wxWidgetsPatched =
    assert lib.assertMsg (pkgs.wxwidgets_3_2.version == "3.2.12") ''
      prusa-slicer: wxwidgets_3_2 was bumped to ${pkgs.wxwidgets_3_2.version}.
      Check whether it includes the Wayland buffer scale fix (wxWidgets bb460779,
      wxWidgets#27335); if so, drop wxwidgets-wayland-buffer-scale.patch and the
      wxGTK-override in modules/nixos/apps/prusa-slicer/default.nix, otherwise
      rebase the patch and update the version in this assertion.
    '';
    pkgs.wxwidgets_3_2.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./wxwidgets-wayland-buffer-scale.patch ];
    });

  prusaSlicerPatched =
    (pkgs.prusa-slicer.override { wxGTK-override = wxWidgetsPatched; }).overrideAttrs
      (old: {
        patches = (old.patches or [ ]) ++ [ ./dedup-secret-store.patch ];
      });

  prusaSlicerWrapped = pkgs.symlinkJoin {
    name = "prusa-slicer-wrapped";
    paths = [ prusaSlicerPatched ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/prusa-slicer \
        --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : "${gstPluginPath}"
    '';
  };
in
{
  options.local.apps.prusa-slicer = {
    enable = lib.mkEnableOption "prusa-slicer";

    mimeTypes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "x-scheme-handler/prusaslicer"
      ];
      description = "MIME types for which PrusaSlicer is the default handler.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ prusaSlicerWrapped ];

    # Register prusaslicer:// URL scheme handler in home-manager
    home-manager.users.${user.name} = {
      xdg.mimeApps.associations.added = lib.genAttrs cfg.mimeTypes (_: "PrusaSlicer.desktop");
      xdg.mimeApps.defaultApplications = lib.genAttrs cfg.mimeTypes (_: "PrusaSlicer.desktop");
    };
  };
}
