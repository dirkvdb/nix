{ config, mkDarwin, ... }: {
  flake.darwinConfigurations."macbook-pro-osx" = mkDarwin {
    system = "aarch64-darwin";
    features = with config.flake.modules; [
      generic.foundation
      generic.shared
      generic.user-tools
      generic.neovim
      darwin.applications
      darwin.core
      darwin.aerospace
    ];
    hostPath = ./configuration.nix;
  };
}
