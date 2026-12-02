{
  lib,
  stdenv,
  fetchFromGitHub,
  rustPlatform,
  addDriverRunpath,
  aws-lc,
  cacert,
  libdrm,
  openssl,
  pkg-config,
  protobuf,
  zstd,
}:

let
  withAmdPlugin = stdenv.hostPlatform.isLinux && stdenv.hostPlatform.isGnu;
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "all-smi";
  version = "0.30.0";

  src = fetchFromGitHub {
    owner = "lablup";
    repo = "all-smi";
    tag = "v${finalAttrs.version}";
    hash = "sha256-Qn2zU9SDRNGd1tQisCNGxtj2pmKgxd16z93FDySlGQE=";
  };

  cargoHash = "sha256-sapi8AcG5RSuigBwNIcm1WzMiB6V9HeCOe7n3FN5ITk=";
  strictDeps = true;

  nativeBuildInputs = [
    pkg-config
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    addDriverRunpath
    protobuf
  ];

  buildInputs = [
    aws-lc
    openssl
    zstd
  ]
  ++ lib.optional withAmdPlugin libdrm;

  cargoBuildFlags = lib.optional withAmdPlugin "--workspace";
  cargoTestFlags = [ "--lib" ];

  preCheck = lib.optionalString stdenv.hostPlatform.isLinux ''
    export SSL_CERT_FILE=${cacert}/etc/ssl/certs/ca-bundle.crt
  '';

  # Host DMI data is not available in the Nix sandbox.
  checkFlags = lib.optionals stdenv.hostPlatform.isLinux [
    "--skip"
    "device::readers::chassis::generic::tests::test_chassis_info_has_dmi_on_linux"
  ];

  # The CLI resolves the AMD companion relative to its own executable.
  postInstall = lib.optionalString withAmdPlugin ''
    mkdir -p "$out/lib/all-smi"
    mv "$out/lib/liball_smi_amd.so" "$out/lib/all-smi/"
  '';

  # Find host-provided vendor libraries (e.g. NVIDIA's NVML) on NixOS.
  postFixup = lib.optionalString stdenv.hostPlatform.isLinux ''
    addDriverRunpath "$out/bin/all-smi"
  '';

  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/all-smi" --version | grep -Fx "all-smi ${finalAttrs.version}"
    runHook postInstallCheck
  '';

  meta = {
    description = "Monitor GPUs, NPUs, CPUs, and memory locally or across a cluster";
    homepage = "https://github.com/lablup/all-smi";
    changelog = "https://github.com/lablup/all-smi/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.asl20;
    mainProgram = "all-smi";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"

      "aarch64-darwin"
    ];
  };
})
