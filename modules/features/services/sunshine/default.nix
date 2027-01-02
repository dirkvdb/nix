{
  flake.modules.nixos.sunshine =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.local.services.sunshine;
      retroCfg = config.local.apps.retro-emulation;

      sunshine-create-display = pkgs.writeShellApplication {
        name = "sunshine-create-display";
        runtimeInputs = [ pkgs.hyprland ];
        text = builtins.readFile ./sunshine-create-display.sh;
      };

      sunshine-remove-display = pkgs.writeShellApplication {
        name = "sunshine-remove-display";
        runtimeInputs = [ pkgs.hyprland ];
        text = builtins.readFile ./sunshine-remove-display.sh;
      };

      mkSunshineLauncher =
        name: args:
        let
          command = "exec ${lib.escapeShellArgs args}";
          # Workspace 11 is the streaming workspace bound to the SUNSHINE output.
          dispatch = ''hl.dsp.exec_cmd(${
            lib.generators.toLua { } command
          }, { workspace = "11 silent", monitor = "SUNSHINE" })'';
        in
        pkgs.writeShellApplication {
          inherit name;
          runtimeInputs = [ pkgs.hyprland ];
          text = ''
            exec hyprctl dispatch ${lib.escapeShellArg dispatch}
          '';
        };

      mkEdenLauncher =
        name: rom:
        mkSunshineLauncher name [
          "${pkgs.eden}/bin/eden"
          "-f"
          "-input-profile"
          "Moonlight"
          "/nas/data/ROMs/switch/${rom}"
        ];

      sunshine-launch-esde = mkSunshineLauncher "sunshine-launch-esde" [ "${pkgs.es-de}/bin/es-de" ];
      sunshine-launch-zelda-botw = mkEdenLauncher "sunshine-launch-zelda-botw" "The Legend of Zelda Breath of the Wild.nsp";
      sunshine-launch-mario-kart = mkEdenLauncher "sunshine-launch-mario-kart" "Mario Kart 8 Deluxe [0100152000022000][v0] (6.77 GB).nsp";
      sunshine-launch-bluey = mkEdenLauncher "sunshine-launch-bluey" "Bluey the Videogame [01008C2019598000][v0].nsp";

      sunshine-kill-eden = pkgs.writeShellApplication {
        name = "sunshine-kill-eden";
        runtimeInputs = [ pkgs.procps ];
        text = ''
          pkill -9 -f '${pkgs.eden}/bin/eden' || true
        '';
      };

    in
    {
      config = lib.mkIf cfg.enable {
        environment.systemPackages = [
          sunshine-create-display
          sunshine-remove-display
          sunshine-kill-eden
        ];

        # Grant the sunshine user service CAP_SYS_NICE (and nothing else) so it
        # can request the EGL high-priority GL context without warning:
        #   "EGL: context priority set to HIGH but CAP_SYS_NICE capability is
        #    missing"
        # systemd user services can't be granted capabilities directly, so we
        # attach them to the binary via `security.wrappers` (file caps) and let
        # the upstream sunshine module's `capSysAdmin` plumbing point ExecStart
        # at the wrapped binary in $wrapperDir.
        security.wrappers.sunshine.capabilities = lib.mkForce "cap_sys_nice+p";

        services.sunshine = {
          enable = true;
          autoStart = true;

          openFirewall = true;

          # Route the systemd user service through `security.wrappers.sunshine`
          # so the binary can carry file capabilities. The upstream module only
          # wires the wrapper into ExecStart when `capSysAdmin = true`, so we
          # enable it here and then strip back the capability set below to only
          # what we actually need (CAP_SYS_NICE for the EGL high-priority
          # context; CAP_SYS_ADMIN isn't required with the wlr capture backend).
          capSysAdmin = true;

          settings = {
            output_name = "SUNSHINE";
            origin_web_ui_allowed = "lan";
            csrf_allowed_origins = "https://mini.lan";
            gamepad = "xone";
            capture = "wlr";
            encoder = "vaapi";
            fec_percentage = 5;
            system_tray = 0;
          };

          applications.apps = [
            {
              name = "Desktop";
              image-path = "desktop.png";
              prep-cmd = [
                {
                  do = "${sunshine-create-display}/bin/sunshine-create-display";
                  undo = "${sunshine-remove-display}/bin/sunshine-remove-display";
                }
              ];
            }
          ]
          ++ lib.optionals retroCfg.enable [
            {
              name = "ES-DE";
              detached = [ "${sunshine-launch-esde}/bin/sunshine-launch-esde" ];
              image-path = "${./esde.png}";
              prep-cmd = [
                {
                  do = "${sunshine-create-display}/bin/sunshine-create-display";
                  undo = "${sunshine-remove-display}/bin/sunshine-remove-display";
                }
              ];
              auto-detach = "true";
            }
            {
              name = "Zelda Breath of the Wild";
              image-path = "${./zelda-botw.png}";
              detached = [ "${sunshine-launch-zelda-botw}/bin/sunshine-launch-zelda-botw" ];
              prep-cmd = [
                {
                  do = "${sunshine-create-display}/bin/sunshine-create-display";
                  undo = "${sunshine-remove-display}/bin/sunshine-remove-display";
                }
                {
                  do = "";
                  undo = "${sunshine-kill-eden}/bin/sunshine-kill-eden";
                }
              ];
              auto-detach = "true";
            }
            {
              name = "Mario Kart 8 Deluxe";
              image-path = "${./mario-kart.png}";
              detached = [ "${sunshine-launch-mario-kart}/bin/sunshine-launch-mario-kart" ];
              prep-cmd = [
                {
                  do = "${sunshine-create-display}/bin/sunshine-create-display";
                  undo = "${sunshine-remove-display}/bin/sunshine-remove-display";
                }
                {
                  do = "";
                  undo = "${sunshine-kill-eden}/bin/sunshine-kill-eden";
                }
              ];
              auto-detach = "true";
            }
            {
              name = "Bluey";
              image-path = "${./bluey.png}";
              detached = [ "${sunshine-launch-bluey}/bin/sunshine-launch-bluey" ];
              prep-cmd = [
                {
                  do = "${sunshine-create-display}/bin/sunshine-create-display";
                  undo = "${sunshine-remove-display}/bin/sunshine-remove-display";
                }
                {
                  do = "";
                  undo = "${sunshine-kill-eden}/bin/sunshine-kill-eden";
                }
              ];
              auto-detach = "true";
            }
          ];
        };
      };
    };
}
