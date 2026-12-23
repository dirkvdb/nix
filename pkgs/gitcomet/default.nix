{
  lib,
  stdenv,
  gitcomet,
  fetchFromGitHub,
  rustPlatform,
  aws-lc,
}:
gitcomet.overrideAttrs (
  finalAttrs: oldAttrs:
  {
    version = "0.4.0";
    src = fetchFromGitHub {
      owner = "Auto-Explore";
      repo = "GitComet";
      tag = "v${finalAttrs.version}";
      hash = "sha256-K5Y1shWLlyZc/G7uTbIp4dPCr0ZjKvc/lhaQJljEtAk=";
    };
    buildInputs = oldAttrs.buildInputs ++ [ aws-lc ];
    doCheck = false;
    cargoDeps = rustPlatform.fetchCargoVendor {
      inherit (finalAttrs) src;
      name = "gitcomet-${finalAttrs.version}";
      hash = "sha256-9rKR6VmCpFe/ExVHgWdT8wcvXul+aMsYiPSw68c0q1o=";
    };
  }
  // lib.optionalAttrs (stdenv.buildPlatform != stdenv.hostPlatform) {
    doInstallCheck = false;
  }
)
