{ inputs, pkgs }:
inputs.map.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs {
  doCheck = false;
}
