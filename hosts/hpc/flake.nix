{
  description = "Run a project's devenv.nix with the HPC nix-rootless CLI";

  inputs = {
    # Use upstream Nixpkgs directly so evaluation does not build devenv-nixpkgs-patched.
    nixpkgs.url = "github:NixOS/nixpkgs/5d2b81a7a3be3e2f832879028e4d60abbf58e9a0";
    # The upstream revision behind devenv's own pin keeps devenv-tasks substitutable.
    devenvNixpkgs.url = "github:NixOS/nixpkgs/674a2028661e550a97400c1cc992b9cca9a668a1";
    devenv = {
      url = "github:cachix/devenv/20c3e819c572af2956a421ce2beb27ce3a6db064";
      inputs.nixpkgs.follows = "devenvNixpkgs";
    };
  };

  nixConfig = {
    extra-substituters = "https://devenv.cachix.org";
    extra-trusted-public-keys = "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw=";
  };

  outputs =
    { devenv, ... }@inputs:
    let
      system = "x86_64-linux";
      project = builtins.getEnv "HPC_DEVENV_PROJECT";
      projectRoot = /. + project;
      state = builtins.getEnv "HPC_DEVENV_STATE";
      projectInputs =
        if builtins.pathExists (projectRoot + "/flake.nix") then
          (builtins.getFlake project).inputs
        else
          { };
      bootstrap = devenv + "/devenv-nix-backend/bootstrap";
      lockFilePath = projectRoot + "/devenv.lock";
      lockedInputs =
        if builtins.pathExists lockFilePath then
          (import (bootstrap + "/resolve-lock.nix") {
            src = projectRoot;
            inherit lockFilePath system;
          }).inputs
        else
          { };
      shellInputs = inputs // projectInputs // lockedInputs;
      pkgs =
        let
          source = shellInputs.nixpkgs;
          lockedNixpkgs =
            if lockedInputs ? nixpkgs then
              let
                lockFile = builtins.fromJSON (builtins.readFile lockFilePath);
                inherit
                  (import (bootstrap + "/lock-sources.nix") {
                    src = projectRoot;
                    inherit lockFile;
                  })
                  resolveInput
                  ;
                node = resolveInput lockFile.nodes.${lockFile.root}.inputs.nixpkgs;
              in
              lockFile.nodes.${node}.locked
            else
              { };
        in
        # A standalone devenv lock may pin Cachix's patched Nixpkgs by default.
        # Use the same upstream revision without building the patched source on HPC.
        if lockedNixpkgs.owner or null == "cachix" && lockedNixpkgs.repo or null == "devenv-nixpkgs" then
          import source.inputs.nixpkgs-src { inherit system; }
        else
          source.legacyPackages.${system} or (import source { inherit system; });
    in
    {
      devShells.${system}.default =
        assert project != "" && state != "" || throw "Run hosts/hpc/devenv.sh from the project root";
        devenv.lib.mkShell {
          inputs = shellInputs;
          inherit pkgs;
          modules = [
            (projectRoot + "/devenv.nix")
            (
              { lib, ... }:
              {
                devenv.root = project;
                devenv.dotfile = "${state}/hpc-devenv/${builtins.hashString "sha256" project}";
                # The default task package imports patched Nixpkgs from devenv's upstream lock.
                task.package = lib.mkDefault devenv.packages.${system}.devenv-tasks;
              }
            )
          ];
        };
    };
}
