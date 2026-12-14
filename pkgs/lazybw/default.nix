{
  lib,
  rustPlatform,
  fetchFromGitHub,
  makeWrapper,
  bitwarden-cli,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "lazybw";
  version = "1.4.0";

  src = fetchFromGitHub {
    owner = "SyscallBrain";
    repo = "lazybw";
    tag = "v${finalAttrs.version}";
    hash = "sha256-QQkf5nTQlpT0XpVUWWxNjt0QTFZXO3hI6NvnPwWP1co=";
  };

  cargoHash = "sha256-9e0acgUA0fV05IQ1tlY1yE/sdkU5i6Ai2MInTIaFu9U=";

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
