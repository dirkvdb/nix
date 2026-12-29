{
  flake.modules.nixos.hermes =
    {
      config,
      inputs,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.local.apps.hermes;
      hermesPackages = inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system};
      desktop =
        if config.local.apps.keepassxc.enable or false then
          hermesPackages.desktop.override {
            # Electron does not auto-detect KeePassXC's Secret Service under Hyprland.
            extraEnv.HERMES_DESKTOP_PASSWORD_STORE = "gnome-libsecret";
          }
        else
          hermesPackages.desktop;

      remote = pkgs.writeScriptBin "hermes" ''
        #!${lib.getExe pkgs.fish}
        if isatty stdin; and isatty stdout
          set tty -t
        else
          set tty -T
        end

        if not set -q argv[1]
          set argv chat --cli
        end
        # ssh passes a command string to the server's login shell (fish on Mediastation).
        set command_line (string join ' ' -- exec hermes (string escape --style=script -- $argv))
        exec ${lib.getExe pkgs.openssh} -a $tty -- ${lib.escapeShellArg cfg.gatewayHost} "$command_line"
      '';
    in
    {
      options.local.apps.hermes = {
        enable = lib.mkEnableOption "Hermes CLI connected to the remote gateway over SSH";
        desktop.enable = lib.mkEnableOption "Hermes Desktop";

        gatewayHost = lib.mkOption {
          type = lib.types.str;
          default = "mediastation";
          description = "SSH destination for the Hermes service account. Its login shell must be fish.";
        };
      };

      config.environment.systemPackages =
        lib.optional cfg.enable remote ++ lib.optional cfg.desktop.enable desktop;
    };
}
