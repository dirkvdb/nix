{ skwir, system }:
package:
let
  pkgs = skwir.inputs.nixpkgs.legacyPackages.${system};
  gstreamerLib = pkgs.lib.getLib pkgs.gst_all_1.gstreamer;
in
package.overrideAttrs (old: {
  # The desktop can export a plugin path for another GStreamer build.
  # Use Skwir's matching plugins, including GStreamer's core elements.
  postFixup =
    builtins.replaceStrings
      [ "--set-default GST_PLUGIN_SYSTEM_PATH_1_0 " ]
      [ "--set GST_PLUGIN_SYSTEM_PATH_1_0 ${gstreamerLib}/lib/gstreamer-1.0:" ]
      old.postFixup;
})
