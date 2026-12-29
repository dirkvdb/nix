{
  flake.modules.darwin.user =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let

      inherit (config.local) user;

    in
    {
      config = lib.mkIf user.enable {
        system.primaryUser = "${user.name}";
        users.knownUsers = [ "${user.name}" ];

        users.users.${user.name} = {
          name = "${user.name}";
          home = "${user.homeDir}";
          isHidden = false;
          shell = user.shell.package;
          uid = 501;
        };

        environment.shells = [
          user.shell.package
        ];

        local.system.shell.fish.enable = lib.mkIf (user.shell.package == pkgs.fish) true;
        local.system.shell.zsh.enable = lib.mkIf (user.shell.package == pkgs.zsh) true;
      };
    };

  flake.modules.nixos.user =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      inherit (config.local) user;

      # Check if neovim is enabled in the local.apps config
      neovimEnabled = config.local.apps.neovim.enable or false;
    in
    {
      config = lib.mkIf user.enable {
        #local.system.shell.fish.enable = lib.mkIf (user.shell.package == pkgs.fish) true;
        #local.system.shell.zsh.enable = lib.mkIf (user.shell.package == pkgs.zsh) true;

        programs.fish.enable = lib.mkIf (user.shell.package == pkgs.fish) true;

        environment.variables = {
          TERMINAL = "ghostty";
          VISUAL = "zeditor";
          EDITOR = if neovimEnabled then "nvim" else "micro";
        };

        # systemd.user.extraConfig = ''
        #   DefaultEnvironment="PATH=/run/current-system/sw/bin"
        # '';

        users.groups.${user.name} = { };

        users.users.${user.name} = {
          isNormalUser = true;
          createHome = true;
          uid = 1000;
          group = "${user.name}";
          extraGroups = [
            "audio"
            "dialout"
            "wheel"
            "hidraw"
            "i2c"
            "input"
            "users"
            "video"
            "render"
          ];
          shell = user.shell.package;
        };

      };
    };
}
