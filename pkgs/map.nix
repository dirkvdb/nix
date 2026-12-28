{ inputs, pkgs }:
inputs.map.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs {
  # The pinned Map flake still hashes gpui-fast 0.1.23, but Cargo.lock uses 0.1.24.
  cargoDeps = pkgs.rustPlatform.importCargoLock {
    lockFile = "${inputs.map}/Cargo.lock";
    outputHashes = {
      # All gpui-fast crates in the lockfile share this Git revision.
      "gpui-fast-0.1.24" = "sha256-C60NeFtpK4P24FaQKEbSdmDqW5i3EVe3Bf5nrn+4VsY=";
      "gpui_platform_web-0.3.0" = "sha256-PYTObTio+1Osfe7lsmfm1hibwTBSBDiY2nB6UbmSTSc=";
    };
  };
  doCheck = false;
}
