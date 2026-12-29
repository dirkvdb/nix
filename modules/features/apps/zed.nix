{
  flake.modules.generic.zed =
    {
      pkgs,
      llmAgentsPkgs,
      config,
      lib,
      mkHome,
      ...
    }:
    let
      cfg = config.local.apps.zed;
      npuCfg = config.hardware.amd-npu or { };
      lemonadePort = (npuCfg.lemonade or { }).port or 13305;
      inherit (config.local) user;
      inherit (config.local) theme;
      mkUserHome = mkHome user.name;
      isHeadless = config.local.headless;
      zedEditorPinned = pkgs.zed-editor-pinned;
      zedPinnedVersion = zedEditorPinned.version;

    in
    {
      options.local.apps.zed = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Enable Zed editor configuration.";
        };

        useLatestUpstream = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Use the pinned upstream Zed version when newer than unstable.";
        };

        package = lib.mkOption {
          type = lib.types.nullOr lib.types.package;
          default =
            if pkgs.stdenv.hostPlatform.isDarwin || isHeadless then
              null
            else if cfg.useLatestUpstream && !(lib.versionOlder zedPinnedVersion pkgs.zed-editor.version) then
              zedEditorPinned
            else
              pkgs.zed-editor;
          description = "Zed package to install, optionally built on another architecture.";
        };

        localModels = lib.mkEnableOption "local model providers in Zed (e.g. lemonade)";

        mimeTypes = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "text/plain"
            "application/x-shellscript"
            "text/x-c"
            "text/x-c++src"
            "text/x-python"
            "text/x-rust"
            "text/x-go"
            "text/x-java"
            "text/javascript"
            "application/json"
            "application/x-yaml"
            "application/toml"
            "text/markdown"
            "text/x-nix"
          ];
          description = "MIME types for which Zed is the default handler.";
        };

        lemonade.models = lib.mkOption {
          type = lib.types.listOf lib.types.attrs;
          default = [
            {
              name = "qwen4-dflash2-35b-a3b-FLM";
              display_name = "Qwen 4 DFlash2 35B-A3B NPU (FLM)";
              max_tokens = 131072;
            }
            {
              name = "Qwen4-35B-A3B";
              display_name = "Qwen 4 35B-A3B";
              max_tokens = 65536;
            }
            {
              name = "Qwen4-35B-A3B-GGUF-UD-Q6_K_XL";
              display_name = "Qwen 4 35B-A3B (UD-Q6_K_XL)";
              max_tokens = 65536;
            }
          ];
          description = "Models to expose from the local lemonade server in Zed.";
        };
      };

      config = lib.mkIf (cfg.enable) (mkUserHome {
        home.sessionVariables = {
          CODEX_PATH = "${llmAgentsPkgs.codex}/bin/codex";
          LEMONADE_API_KEY = "dummy";
        };

        xdg.mimeApps.defaultApplications = lib.genAttrs cfg.mimeTypes (_: "dev.zed.Zed.desktop");

        stylix.targets.zed.enable = false;

        programs.zed-editor = {
          enable = true;
          mutableUserSettings = true;
          themes.charcoal-grove = ../../../configs/themes/charcoal-grove.json;
          package = cfg.package;

          extensions = [
            "catppuccin-icons"
            "color-highlight"
            "dockerfile"
            "git-firefly"
            "just"
            "glsl"
            "log"
            "lua"
            "neocmake"
            "nix"
            "rainbow-csv"
            "tombi"
            "toml"
            "groovy"
          ];

          extraPackages = pkgs.lib.mkIf (!pkgs.stdenv.hostPlatform.isDarwin) (
            with pkgs;
            [
              nixd
              tombi
              color-lsp
              nixfmt-rs
              just-formatter
              just-lsp
              bash-language-server
              shellcheck
              groovy-language-server
              lua-language-server
              # Unstable FastMCP is broken with MCP 2.x; use the stable package for now.
              pkgs.mcp-nixos
              uv # for mcp server launch support
              bubblewrap
            ]
          );

          userSettings = lib.mkMerge [
            (lib.mkIf cfg.localModels {
              language_models = {
                openai_compatible = {
                  lemonade = {
                    api_url = "http://mini.fritz.box:${toString lemonadePort}/api/v0";
                    available_models = cfg.lemonade.models;
                  };
                };
              };
            })
            {
              cli_default_open_behavior = "new_window";
              vim_mode = true;
              vim = {
                highlight_on_yank_duration = 500;
              };
              relative_line_numbers = "enabled";
              autosave = "on_focus_change";
              colorize_brackets = true;
              scroll_sensitivity = 3.0;
              vertical_scroll_margin = 999;
              scroll_beyond_last_line = "one_page";
              markdown_preview = {
                limit_content_width = false;
              };

              agent_ui_font_size = 15.0;
              ui_font_size = 13.0;
              ui_font_family = theme.uiFont;
              ui_font_features = {
                calt = 0;
              };

              icon_theme = {
                mode = "light";
                light = "Catppuccin Mocha";
                dark = "Catppuccin Mocha";
              };

              title_bar = {
                show_branch_status_icon = true;
              };

              collaboration_panel = {
                dock = "left";
              };

              git_panel = {
                tree_view = true;
                dock = "left";
              };

              agent = {
                dock = "right";
                limit_content_width = false;
                threads_sidebar = {
                  position = "right";
                };
                use_modifier_to_send = true;
                default_profile = "write";
                show_turn_stats = true;
                play_sound_when_agent_done = "always";
                commit_message_model = {
                  provider = "copilot_chat";
                  model = "gpt-6-luna";
                  enable_thinking = false;
                };
                inline_assistant_model = {
                  provider = "copilot_chat";
                  model = "gpt-6.2-sol";
                };
                sandbox_permissions = {
                  allow_unsandboxed = true;
                };
                tool_permissions = {
                  default = "allow";
                };
                default_model = {
                  effort = "medium";
                  enable_thinking = true;
                  provider = "openai-subscribed";
                  model = "gpt-6.2-sol";
                };
              };
              edit_predictions = {
                provider = "copilot";
              };
              git = {
                inline_blame = {
                  enabled = false;
                };
              };
              gutter = {
                folds = false;
                min_line_number_digits = 3;
              };
              project_panel = {
                dock = "left";
                hide_gitignore = true;
                entry_spacing = "standard";
                indent_size = 13;
                indent_guides = {
                  show = "always";
                };
              };
              telemetry = {
                metrics = false;
              };
              buffer_font_family = theme.codeFont;
              buffer_font_weight = 400.0;
              buffer_font_size = theme.codeFontSize;
              buffer_font_features = {
                liga = true;
              };
              tab_bar = {
                show_nav_history_buttons = false;
              };
              outline_panel = {
                dock = "right";
              };
              terminal = {
                dock = "bottom";
                font_size = theme.terminalFontSize + 1;
                line_height = "standard";
                font_family = theme.terminalFont;
              };
              theme = {
                mode = "dark";
                light = "Charcoal Grove Light";
                dark = "Charcoal Grove";
              };
              lsp = {
                bash-language-server = lib.mkIf (!pkgs.stdenv.hostPlatform.isDarwin) {
                  binary = {
                    path = "${pkgs.bash-language-server}/bin/bash-language-server";
                    arguments = [ "start" ];
                  };
                };
                nixd = lib.mkIf (!pkgs.stdenv.hostPlatform.isDarwin) {
                  binary = {
                    path = "${pkgs.nixd}/bin/nixd";
                  };
                };
                lua-language-server = lib.mkIf (!pkgs.stdenv.hostPlatform.isDarwin) {
                  binary = {
                    path = "${pkgs.lua-language-server}/bin/lua-language-server";
                  };
                };
                tombi = lib.mkMerge [
                  {
                    binary = {
                      arguments = [
                        "lsp"
                        "-v"
                      ];
                      env = {
                        NO_COLOR = "true";
                      };
                    };
                  }
                  (lib.mkIf (!pkgs.stdenv.hostPlatform.isDarwin) {
                    binary = {
                      path = "${pkgs.tombi}/bin/tombi";
                    };
                  })
                ];
              };
              languages = {
                Python = {
                  language_servers = [
                    "!basedpyright"
                    "!pyright"
                    "ty"
                    "ruff"
                  ];
                };
                Nix = {
                  format_on_save = "on";
                  language_servers = [
                    "!nil"
                    "nixd"
                  ];
                  formatter = {
                    external = {
                      command = "nixfmt";
                    };
                  };
                };
                Rust = {
                  language_servers = [
                    "!cargo-appraiser"
                    "..."
                  ];
                };
                TOML = {
                  formatter = {
                    language_server = {
                      name = "tombi";
                    };
                  };
                  inlay_hints = {
                    enabled = true;
                  };
                };
              };
              diagnostics = {
                inline = {
                  enabled = true;
                };
              };
              profiles = {
                laptop = {
                  settings = {
                    buffer_font_size = 14;
                    ui_font_size = 14;
                  };
                };
                presentation = {
                  settings = {
                    buffer_font_size = 20;
                    ui_font_size = 18;
                  };
                };
              };

              agent_servers = {
                codex-acp = {
                  default_config_options = {
                    reasoning_effort = "medium";
                    model = "gpt-5.6-luna";
                  };
                  type = "registry";
                };
                copilot = lib.mkMerge [
                  {
                    type = "custom";
                  }
                  (lib.mkIf (!pkgs.stdenv.hostPlatform.isDarwin) {
                    command = "${llmAgentsPkgs.copilot-cli}/bin/copilot";
                    args = [
                      "--acp"
                      "--stdio"
                      "--allow-all-tools"
                      "--allow-all-urls"
                    ];
                  })
                ];
                opencode = {
                  type = "custom";
                  command = "${llmAgentsPkgs.opencode2}/bin/opencode2";
                  args = [ "acp" ];
                };
              };
            }
          ];

          userKeymaps = [
            {
              context = "Editor";
              bindings = {
                "alt-u" = "editor::SwitchSourceHeader";
                "alt-d" = "editor::SelectNext";
              };
            }
            {
              context = "Editor && vim_mode != insert";
              bindings = {
                "alt-o" = "editor::SelectLargerSyntaxNode";
                "alt-i" = "editor::SelectSmallerSyntaxNode";
                "alt-m" = [
                  "workspace::SendKeystrokes"
                  "] m z z"
                ];
                "alt-M" = [
                  "workspace::SendKeystrokes"
                  "[ m z z"
                ];
              };
            }
            {
              context = "Workspace || Editor";
              bindings = {
                "ctrl-h" = "workspace::ActivatePaneLeft";
                "ctrl-l" = "workspace::ActivatePaneRight";
                "ctrl-k" = "workspace::ActivatePaneUp";
                "ctrl-j" = "workspace::ActivatePaneDown";
                "alt-h" = "workspace::ToggleLeftDock";
                "alt-l" = "workspace::ToggleRightDock";
                "alt-j" = "workspace::ToggleBottomDock";
              };
            }
            {
              context = "vim_mode == normal";
              bindings = {
                "space p" = "editor::Format";
              };
            }
            {
              context = "vim_mode == visual";
              bindings = {
                "shift-j" = "editor::MoveLineDown";
                "shift-k" = "editor::MoveLineUp";
                "shift-s" = "vim::PushAddSurrounds";
              };
            }
            {
              context = "Pane";
              bindings = {
                "alt-shift-l" = "pane::ActivateNextItem";
                "alt-shift-h" = "pane::ActivatePreviousItem";
              };
            }
            {
              context = "vim_mode == normal || (Pane && !Editor && !Terminal)";
              bindings = {
                "space w" = "pane::CloseActiveItem";
                "space v" = "pane::SplitRight";
                "space g" = "git_panel::ToggleFocus";
                "space h" = "workspace::ActivateNextPane";
                "space l" = "workspace::ActivatePreviousPane";
              };
            }
            {
              context = "Dock";
              bindings = {
                "alt-e" = "editor::ToggleFocus";
              };
            }
            {
              context = "Editor";
              bindings = {
                "alt-`" = "terminal_panel::ToggleFocus";
              };
            }
            {
              context = "Workspace && !Editor";
              bindings = {
                "alt-`" = "editor::ToggleFocus";
              };
            }
            {
              context = "(VimControl && !menu)";
              bindings = {
                "ctrl-d" = [
                  "workspace::SendKeystrokes"
                  "ctrl-d z z"
                ];
                "ctrl-u" = [
                  "workspace::SendKeystrokes"
                  "ctrl-u z z"
                ];
              };
            }
            {
              context = "(vim_mode == normal && !Terminal) || (GitPanel && vim_mode == normal)";
              bindings = {
                "space f" = "file_finder::Toggle";
                "space S" = "project_symbols::Toggle";
                "space s" = "outline::Toggle";
                "space k" = "workspace::ToggleZoom";
              };
            }
            {
              context = "Editor && vim_mode == insert && !VimWaiting";
              bindings = {
                "j k" = [
                  "workspace::SendKeystrokes"
                  "escape : w enter"
                ];
              };
            }
            {
              # Context-free bindings take precedence over context-specific defaults.
              bindings = {
                "secondary-shift-t" = [
                  "task::Spawn"
                  {
                    task_name = "Test project";
                    reveal_target = "dock";
                  }
                ];
                "secondary-shift-b" = [
                  "task::Spawn"
                  {
                    task_name = "Build project";
                    reveal_target = "dock";
                  }
                ];
                "secondary-shift-e" = [
                  "task::Spawn"
                  {
                    task_name = "Execute project";
                    reveal_target = "dock";
                  }
                ];
              };
            }
            {
              context = "vim_operator == a || vim_operator == i || vim_operator == cs";
              bindings = {
                # Traditional Vim behavior
                # q = "vim::AnyQuotes";
                # b = "vim::AnyBrackets";

                # mini.ai plugin behavior
                q = "vim::MiniQuotes";
                b = "vim::MiniBrackets";
              };
            }
          ];

          userTasks = [
            {
              label = "Execute project";
              command = "just";
              args = [ "run" ];
              use_new_terminal = false;
              allow_concurrent_runs = false;
              reveal = "always";
            }
            {
              label = "Build project";
              command = "just";
              args = [ "build" ];
              use_new_terminal = false;
              allow_concurrent_runs = false;
              reveal = "always";
            }
            {
              label = "Test project";
              command = "just";
              args = [ "test" ];
              env = {
                RUST_BACKTRACE = "1";
              };
              use_new_terminal = false;
              allow_concurrent_runs = false;
              reveal = "always";
            }
            {
              label = "Test project in debug mode";
              command = "just";
              args = [ "test_debug" ];
              env = {
                RUST_LOG = "emission_inventory_framework=debug";
                RUST_BACKTRACE = "1";
              };
              use_new_terminal = false;
              allow_concurrent_runs = false;
              reveal = "always";
            }
          ];
        };
      });
    };
}
