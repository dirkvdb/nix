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
    version = "0.3.6";
    src = fetchFromGitHub {
      owner = "Auto-Explore";
      repo = "GitComet";
      tag = "v${finalAttrs.version}";
      hash = "sha256-5NHVjT+Lew/3UdgxH1Mfq3+68fi0zY0M0dWQ/qg5Tlg=";
    };
    buildInputs = oldAttrs.buildInputs ++ [ aws-lc ];
    doCheck = false;
    cargoDeps = rustPlatform.fetchCargoVendor {
      inherit (finalAttrs) src;
      name = "gitcomet-${finalAttrs.version}";
      hash = "sha256-fC6i5D3TIpkW54VTqYLkwlucsSnehVaks1P5HvR98Fo=";
    };
  }
  // lib.optionalAttrs (stdenv.buildPlatform != stdenv.hostPlatform) {
    doInstallCheck = false;
  }
)
