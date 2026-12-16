{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:
let
  version = "1.19.0";
  cargoFlags = [
    "-p"
    "localsend-cli"
  ];
in
rustPlatform.buildRustPackage {
  pname = "localsend-cli";
  inherit version;

  src = fetchFromGitHub {
    owner = "localsend";
    repo = "localsend";
    tag = "v${version}";
    hash = "sha256-9HDKDdYhiDow71C3xlgkBNnTFKM18QoTa3YADh6Dz88=";
  };

  cargoHash = "sha256-Wkkn+gpYcvmYTVejwuq9PfVsfFm3IwwZQpRUuC7Ir8M=";
  cargoBuildFlags = cargoFlags;
  cargoInstallFlags = cargoFlags;
  doCheck = false;

  postInstall = ''
    install -Dm644 LICENSE $out/share/licenses/localsend-cli/LICENSE
  '';

  meta = {
    description = "Official terminal client for LocalSend";
    homepage = "https://github.com/localsend/localsend/tree/v${version}/cli";
    license = lib.licenses.asl20;
    mainProgram = "localsend-cli";
    platforms = lib.platforms.linux;
  };
}
