{
  flake.modules.darwin.nix =
    {
      system,
      ...
    }:
    {
      nixpkgs.hostPlatform = system;
    };

  flake.modules.nixos.nix =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib) mkIf;
      inherit (config.local) user;
      sopsEnabled = config.local.apps.sops.enable or false;
    in
    {
      nix = {
        daemonCPUSchedPolicy = "idle";
        daemonIOSchedClass = "idle";
        optimise.automatic = true;
        settings.netrc-file = mkIf (
          user.enable && sopsEnabled
        ) config.sops.templates."cloudsmith-netrc".path;
      };

      environment.systemPackages = with pkgs; [
        nixfmt-rs
        nix-output-monitor
      ];

      sops.templates."cloudsmith-netrc" = mkIf (user.enable && sopsEnabled) {
        owner = user.name;
        mode = "0400";
        content = ''
          machine nix.cloudsmith.io
          login ${config.sops.placeholder.cloudsmith_username}
          password ${config.sops.placeholder.cloudsmith_api_key}
        '';
      };

      sops.templates."user-nix-conf" = mkIf (user.enable && sopsEnabled) {
        path = "/home/${user.name}/.config/nix/nix.conf";
        owner = user.name;
        mode = "0400";
        content = "access-tokens = github.com=${config.sops.placeholder.github_token}\n";
      };
    };
}
