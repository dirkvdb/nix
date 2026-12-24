{
  pkgs,
  lib,
  inputs,
  config,
  ...
}:
let
  inherit (config.local) user;

  hyprpolkitagentPatched = pkgs.hyprpolkitagent.override {
    hyprtoolkit = pkgs.hyprtoolkit.overrideAttrs (old: {
      # Backport the null-window guard in textbox text-load callbacks from Hyprtoolkit 0.8.0.
      patches = (old.patches or [ ]) ++ [
        (pkgs.fetchurl {
          url = "https://github.com/hyprwm/hyprtoolkit/commit/a1d87da0feeca4fdb3f10060079da9411d07607d.patch";
          hash = "sha256-5ZwMA4hS6LiIT315pXNmPbrOu/qF1iegZDWjlbuMBJI=";
        })
      ];
    });
  };

  # Reuse Aurora's checked Stage 2 build without importing its installer or desktop.
  aurora = inputs.aurora.nixosConfigurations;
  auroraPkgs = aurora.aurora-minimal.pkgs;
  mapBorealis = import ./map-borealis.nix {
    inherit lib;
    mesa = config.hardware.graphics.package;
  };
  stage2System =
    if config.aurora.hardware.edge then aurora.aurora-minimal-edge else aurora.aurora-minimal;
  stage2Config =
    (stage2System.extendModules {
      modules = [ { aurora.stage2.requiredBoards = [ "j414s" ]; } ];
    }).config;
in
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/import.nix
    ../../modules/home/import.nix

    # The hardware-only module omits SEP. Scope Aurora's patched packages to
    # its SEP module rather than overlaying the host's package set.
    (
      { config, lib, ... }:
      import "${inputs.aurora}/modules/sep.nix" {
        inherit config lib;
        pkgs = aurora.aurora-minimal.pkgs;
      }
    )

    inputs.stylix.nixosModules.stylix
    inputs.nixos-hardware.nixosModules.common-hidpi
    inputs.nixos-hardware.nixosModules.common-pc-ssd
  ];

  config = {
    system.stateVersion = "26.05"; # Version at install time, never change

    nix = {
      distributedBuilds = true;
      buildMachines = [
        {
          hostName = "mini.fritz.box";
          protocol = "ssh-ng";
          sshUser = "nix-ssh";
          sshKey = "/etc/ssh/ssh_host_ed25519_key";
          systems = [ "x86_64-linux" ];
          maxJobs = 20;

          supportedFeatures = [
            "benchmark"
            "big-parallel"
            "kvm"
            "nixos-test"
          ];
        }
      ];
      settings.builders-use-substitutes = true;
    };

    programs.ssh.knownHosts."mini.fritz.box" = {
      extraHostNames = [ "mini" ];
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIChJpt2O/Vl9QeHHLojMLVKxdyhsdZ7/s18RpRmZRdf/";
    };

    # Keep runtime emulation, but send x86_64 cross-builds to mini, not QEMU.
    boot.binfmt.addEmulatedSystemsToNixSandbox = false;

    # Enable ZRAM for memory compression
    zramSwap = {
      enable = true;
      memoryPercent = 50; # Use up to 50% of RAM for compressed swap
      algorithm = "zstd"; # Modern, fast compression algorithm
    };

    stylix = {
      enable = true;
    };

    local = {
      user = {
        enable = true;
        name = "dirk";
        home-manager.enable = true;
        shell.package = pkgs.fish;
      };

      theme.preset = "everforest";

      system = {
        cpu.cores = 12;
        binfmt.enable = true;

        nix = {
          armCache.enable = true;
          ld.enable = true;
        };

        boot = {
          canTouchEfi = false;
          graphical = true;
          systemd = {
            enable = true;
          };
        };

        loginmanager.sddm = {
          enable = true;
          autologin.enable = true;
          defaultUser = user.name;
          display = "eDP-1";
        };

        input.keyboard.via = true;

        audio.pipewire = {
          enable = true;
          airplay = false;
        };

        network = {
          enable = true;
          hostname = "macbook-pro";
          networkmanager = {
            enable = true;
            enableIpv6 = true;
            wifi.backend = "wpa_supplicant";
          };
        };

        nfs-mounts = {
          enable = true;
          presets.nas = true;
        };

        utils = {
          sysadmin = true;
          dev = true;
        };

        bluetooth.enable = true;
        fonts.enable = true;
      };

      services = {
        fwupd.enable = true;
        hyprmoncfg.enable = true;
        nordvpn = {
          enable = true;
          localDns = true;
        };
        power-profiles-daemon.enable = true;
        printing.enable = true;
        ssh.enable = true;
        syncthing = {
          enable = true;
          shares.secrets = true;
        };
        tailscale = {
          enable = true;
          personalEnrollment = true;
        };
        vpnjumphost = {
          enable = true;
          autostart = false;
        };

      };

      desktop = {
        enable = true;
        displayScale = 2.0;
        hyprland.polkitAgentCommand = "${hyprpolkitagentPatched}/libexec/hyprpolkitagent";
        noctalia = {
          enable = true;
          fingerprint.enable = true;
        };
      };

      apps = {
        aichat.enable = true;
        bitwarden.enable = true;
        celluloid.enable = true;
        chatgpt.enable = true;
        direnv.enable = true;

        foliate.enable = true;
        ghostty.enable = true;
        herdr.enable = true;
        hermes = {
          enable = true;
          desktop.enable = true;
        };
        keepassxc = {
          enable = true;
          databasePaths = [
            "${config.local.services.syncthing.shares.secretsPath}/Desktop.kdbx"
          ];
          keyfilePath = "${user.homeDir}/.local/share/desktop.key";
        };
        localsend.enable = true;
        map = {
          enable = true;
          vulkanIcd = "${mapBorealis}/share/vulkan/icd.d/aurora_icd.aarch64.json";
        };
        matrix.enable = true;
        mcp.dockhand.enable = true;
        moonlight.enable = true;
        mqtt.enable = true;
        neovim.enable = true;
        obsidian = {
          enable = true;
          vaults.notes = "Documents/Notes";
        };
        opencode.enable = true;
        panda-reader.enable = true;
        pi-coding-agent.enable = true;
        skwir.enable = true;
        solidcraft.enable = true;
        sops = {
          enable = true;
          ageKeyFile = {
            path = "${user.homeDir}/.config/sops/age/keys.txt";
          };
        };
        spotifast.enable = true;
        teams.enable = true;
        topq.enable = true;
        whatsapp.enable = true;
        zathura.enable = true;
        zed = {
          enable = true;
          package = pkgs.zed-editor;
          localModels = true;
        };
        zedRemoteOpen.receiver.enable = true;
      };
    };

    assertions = [
      {
        assertion = lib.versionOlder pkgs.hyprtoolkit.version "0.8.0";
        message = "Hyprtoolkit ${pkgs.hyprtoolkit.version} includes the textbox fix. Remove hyprpolkitagentPatched and the MacBook's polkitAgentCommand override.";
      }
      {
        assertion =
          stage2Config.boot.kernelPackages.kernel.outPath == config.boot.kernelPackages.kernel.outPath;
        message = "Aurora Stage 2 device trees must come from the MacBook's configured kernel.";
      }
    ];
    system.build.auroraStage2 = stage2Config.system.build.auroraStage2;
    boot.loader.systemd-boot.extraFiles."m1n1/boot.bin" =
      "${config.system.build.auroraStage2}/boot.bin";

    # Aurora uses a separate vendor firmware search path. On this install,
    # /lib/firmware already exists, so Aurora cannot link it to the system tree.
    system.activationScripts.macbookAvdFirmware = {
      deps = [ "auroraFirmwarePath" ];
      text = ''
        if [ -d /lib/firmware ] && [ ! -L /lib/firmware ] \
          && [ ! -e /lib/firmware/apple ] && [ ! -L /lib/firmware/apple ]; then
          ln -s /run/current-system/firmware/apple /lib/firmware/apple
        fi
      '';
    };

    # Autologin and SSH-agent sudo do not supply a password to re-arm Touch ID.
    aurora.sep.requirePasswordAfterBoot = false;

    services.fprintd.package = inputs.aurora.packages.${pkgs.stdenv.hostPlatform.system}.fprintd;
    security.pam.services.sudo.fprintAuth = false;
    # Bitwarden uses the shared polkit PAM stack, unlike Noctalia's direct fprintd access.
    security.pam.services.polkit-1.fprintAuth = config.local.apps.bitwarden.enable;

    # The hardware-only module hardwires speakerguardd v2. This Mac lacks its
    # tuning bundle, so use Aurora's supported Asahi DSP + speakersafetyd stack.
    aurora.hardware.audio.enable = false;
    services.pipewire = {
      package = auroraPkgs.aurora-pipewire;
      wireplumber = {
        enable = true;
        configPackages = [
          auroraPkgs.asahi-audio
          auroraPkgs.aurora-audio-legacy-speakers
        ];
        extraLv2Packages = auroraPkgs.aurora-audio-legacy-speakers.requiredLv2Packages;
      };
    };
    environment.variables.ALSA_CONFIG_UCM2 = "${auroraPkgs.alsa-ucm-conf-asahi}/share/alsa/ucm2";
    environment.etc."pulse/client.conf".text = "autospawn = no\n";
    environment.etc."aurora/speaker-stack.conf".text = "stack=speakersafetyd\n";
    environment.etc."aurora/wireplumber-data-dirs".text =
      config.systemd.user.services.wireplumber.environment.XDG_DATA_DIRS;

    systemd.packages = [ auroraPkgs.speakersafetyd-nixpkgs ];
    services.udev.packages = [ auroraPkgs.speakersafetyd-nixpkgs ];
    systemd.services.speakersafetyd = {
      overrideStrategy = "asDropin";
      path = [ auroraPkgs.aurora-alsa-utils ];
      serviceConfig.ExecStartPre = [
        "+${auroraPkgs.aurora-speaker-stack}/bin/aurora-speaker-stack interlock-apply"
      ];
    };

    # Swap fn and left ctrl keys on MacBook keyboard
    # fnmode=2 Use function keys by default
    boot.extraModprobeConfig = ''
      options hid-apple swap_fn_leftctrl=1
      options hid-apple swap_opt_cmd=1
      options hid_apple fnmode=2
      options appledrm show_notch=1
    '';

    # Remap Caps Lock to Escape (tap) / arrow layer (hold) using kanata (only for built-in keyboard)
    # The hardware address (2a9b30000) is stable for this M2 MacBook Pro model
    # If it changes on a different MacBook model, find it with:
    # ls -la /dev/input/by-path/ | grep kbd
    services.kanata = {
      enable = true;
      keyboards.default = {
        devices = [
          "/dev/input/by-path/platform-2a9b30000.input-event-kbd"
        ];
        extraDefCfg = "process-unmapped-keys yes";
        config = ''
          (defsrc
            caps
            1 2 3 4 5 6 7 8 9 0
            q w e r t y u i o p
            a s d f g h j k l ; ' \
            z x c v b n m , . /
          )

          (deflayer base
            @cap
            1 2 3 4 5 6 7 8 9 0
            q w e r t y u i o p
            (chord chords a) s d f g h j k l (chord chords ;) ' \
            z x c v b n m , . /
          )

          (defchords chords 200
            (a ;) S-min
            (a) @syma
            (;) @symsemi
          )

          (defalias
            cap (tap-hold-release 200 200 esc (layer-while-held arrows))
            ;; tap: a    hold: symbols layer    early tap if same hand keys are pressed
            ;; other keys (like space) do NOT trigger early hold - waits for full timeout
            syma (tap-hold-tap-keys 200 200 a (layer-while-held symbols) (1 2 3 4 5 q w e r t s d f g z x c v b spc))
            ;; tap: ;    hold: symbols layer    early tap if same hand keys are pressed
            ;; other keys (like space) do NOT trigger early hold - waits for full timeout
            symsemi (tap-hold-tap-keys 200 200 ; (layer-while-held symbols) (6 7 8 9 0 y u i o p h j k l ' \ n m , . / spc))
          )

          (deflayer arrows
            _
            _ _ _ _ _ _ _ _ _ _
            _ _ _ _ _ _ _ _ _ _
            _ _ _ _ _ left down up rght _ _ _
            _ _ _ _ _ _ _ _ _ _
          )

          (deflayer symbols
            _
            _ _ _ _ _ _ _ _ _ _
            grv S-grv S-3 S-7 S-\ S-6 S-[ S-] [ ]
            S-min S-1 S-; = S-4 S-2 S-9 S-0 S-' S-min _ _
            S-5 S-/ S-8 S-= \ / - S-, S-. '
          )
        '';
      };
    };

    services.libinput = {
      enable = true;
      touchpad = {
        disableWhileTyping = true;
        middleEmulation = false;
        tapping = true;
        naturalScrolling = true;
      };
    };

    environment.systemPackages =
      with pkgs;
      [
        auroraPkgs.aurora-alsa-utils
        auroraPkgs.aurora-speaker-stack
        brightnessctl
        gliff
        make-slack-great-again
        music-assistant-desktop
        stream-tube-desktop
        vulkan-tools
      ]
      ++ pkgs.lib.optional config.local.apps.bitwarden.enable (
        pkgs.runCommand "bitwarden-polkit-policy" { } ''
          actions=share/polkit-1/actions
          install -Dm644 "${pkgs.bitwarden-desktop}/$actions/com.bitwarden.Bitwarden.policy" \
            "$out/$actions/com.bitwarden.Bitwarden.policy"
        ''
      );
  };
}
