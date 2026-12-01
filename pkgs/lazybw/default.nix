{
  lib,
  rustPlatform,
  fetchFromGitHub,
  makeWrapper,
  bitwarden-cli,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "lazybw";
  version = "1.3.0";

  src = fetchFromGitHub {
    owner = "SyscallBrain";
    repo = "lazybw";
    tag = "v${finalAttrs.version}";
    hash = "sha256-ZdAGtmKji0FgdKISGX8BVF/7t3/xSJzxhmwQdzPt5PU=";
  };

  cargoHash = "sha256-PEooqRwdCASPjfGzi16EhQzg6NhBiXkq37PDQpNO1k8=";

  nativeBuildInputs = [ makeWrapper ];

  cargoBuildFlags = [
    "-p"
    "lazybw"
  ];
  cargoInstallFlags = finalAttrs.cargoBuildFlags;

  doCheck = false;

  postInstall = ''
    wrapProgram $out/bin/lazybw \
      --prefix PATH : ${lib.makeBinPath [ bitwarden-cli ]}
  '';

  meta = {
    description = "Keyboard-first terminal UI for the Bitwarden vault";
    homepage = "https://github.com/SyscallBrain/lazybw";
    license = lib.licenses.mit;
    mainProgram = "lazybw";
    platforms = lib.platforms.linux;
  };
})
