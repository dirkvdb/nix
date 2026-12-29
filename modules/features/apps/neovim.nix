{
  flake.modules.generic.neovim =
    {
      lib,
      pkgs,
      config,
      mkHome,
      ...
    }:
    let
      inherit (config.local) user;
      cfg = config.local.apps.neovim;
      isHeadless = config.local.headless;
      mkUserHome = mkHome user.name;

      # Helper to create keymaps more concisely
      mkKeymap = mode: key: action: desc: {
        inherit mode key action;
        silent = true;
        noremap = true;
        inherit desc;
      };
    in
    {
      options.local.apps.neovim = {
        enable = lib.mkEnableOption "Neovim text editor";
      };

      config = lib.mkIf cfg.enable (mkUserHome {
        programs.nvf = {
          enable = true;

          settings = {
            vim.viAlias = true;
            vim.vimAlias = true;
            vim.lsp = {
              enable = true;
            };

            vim.languages = {
              clang.enable = true;
              lua.enable = true;
              nix.enable = true;
              python.enable = true;
              rust.enable = true;
              enableTreesitter = true;
            };

            vim.treesitter = {
              enable = true;
              fold = false;
            };

            vim.treesitter.textobjects = {
              enable = false; # Disable until this gets fixed https://github.com/NotAShelf/nvf/issues/1312
              setupOpts = {
                select = {
                  enable = true;
                  lookahead = true;
                  keymaps = {
                    af = "@function.outer";
                    "if" = "@function.inner";
                    ac = "@class.outer";
                    ic = "@class.inner";
                    aa = "@parameter.outer";
                    ia = "@parameter.inner";
                    at = "@tag.outer";
                    it = "@tag.inner";
                    gc = "@comment.outer";
                  };
                };
                move = {
                  enable = true;
                  set_jumps = true;
                  goto_next_start = {
                    "]m" = "@function.outer";
                    "]]" = [
                      "@class.outer"
                      "@function.outer"
                    ];
                    "]/" = "@comment.outer";
                    "]*" = "@comment.outer";
                  };
                  goto_next_end = {
                    "]M" = "@function.outer";
                    "][" = [
                      "@class.outer"
                      "@function.outer"
                    ];
                  };
                  goto_previous_start = {
                    "[m" = "@function.outer";
                    "[[" = [
                      "@class.outer"
                      "@function.outer"
                    ];
                    "[/" = "@comment.outer";
                    "[*" = "@comment.outer";
                  };
                  goto_previous_end = {
                    "[M" = "@function.outer";
                    "[]" = [
                      "@class.outer"
                      "@function.outer"
                    ];
                  };
                };
              };
            };

            vim.autocomplete.nvim-cmp = {
              enable = true;
            };

            vim.options = {
              wrap = false;
              tabstop = 4;
              shiftwidth = 8;
              number = true;
              relativenumber = true;
              cursorline = true;
              cursorlineopt = "both";
            }
            // lib.optionalAttrs (!isHeadless) {
              clipboard = "unnamedplus";
            };

            vim.extraPackages = lib.optionals (pkgs.stdenv.hostPlatform.isLinux && !isHeadless) [
              pkgs.wl-clipboard
            ];

            vim.diagnostics = {
              enable = true;
              config = {
                virtual_text = true;
                underline = true;
                signs = true;
                update_in_insert = true;
              };
            };

            vim.assistant.copilot = {
              enable = true;
              setupOpts = {
                suggestion = {
                  auto_trigger = true;
                };
              };
            };

            vim.visuals.cinnamon-nvim = {
              enable = true;
              setupOpts = {
                keymaps = {
                  basic = true;
                  extra = true;
                };
                options = {
                  mode = "cursor";
                };
              };
            };

            vim.statusline.lualine = {
              enable = true;
            };

            vim.tabline.nvimBufferline = {
              enable = true;
              setupOpts = {
                options = {
                  numbers = "none"; # Hide buffer numbers (or use "ordinal" for 1,2,3...)
                };
              };
            };

            vim.binds.whichKey = {
              enable = true;
            };

            vim.utility.surround = {
              enable = true;
            };

            # mini.nvim modules
            vim.mini = {
              ai.enable = true; # Better text objects
              pairs.enable = true; # Auto-pair brackets/quotes
              surround = {
                enable = true; # Add/change/delete surroundings
                setupOpts = {
                  mappings = {
                    add_visual = "S";
                  };
                };
              };
            };

            # LSP diagnostics configuration
            vim.lsp.mappings = {
              goToDeclaration = "gD";
              goToDefinition = "gd";
              hover = "K";
              listReferences = "gr";
              nextDiagnostic = "]d";
              previousDiagnostic = "[d";
              openDiagnosticFloat = "<leader>d";
            };

            vim.filetree.neo-tree = {
              enable = true;
              setupOpts = {
                close_if_last_window = true;
                enable_git_status = true;
                enable_diagnostics = true;
                window = {
                  width = 30;
                };
                filesystem = {
                  follow_current_file = {
                    enabled = true;
                  };
                  hijack_netrw_behavior = "disabled";
                };
              };
            };

            vim.utility.outline.aerial-nvim = {
              enable = true;
              mappings.toggle = "<leader>s";
              setupOpts = {
                backends = [
                  "treesitter"
                  "lsp"
                  "markdown"
                ];
                layout = {
                  default_direction = "prefer_right";
                };
              };
            };

            vim.telescope = {
              enable = true;
              mappings = {
                findFiles = "<leader>f";
                liveGrep = null;
                buffers = null;
                diagnostics = null;
                findProjects = null;
                gitFiles = null;
                lspDefinitions = null;
                lspDocumentSymbols = null;
                lspImplementations = null;
                lspReferences = null;
                lspTypeDefinitions = null;
                lspWorkspaceSymbols = null;
                resume = null;
                treesitter = null;
                helpTags = null;
                open = null;
                gitCommits = null;
                gitBufferCommits = null;
                gitBranches = null;
                gitStatus = null;
                gitStash = null;
              };
            };

            vim.keymaps = [
              (mkKeymap "n" "<leader>e" "<cmd>Neotree toggle<CR>" "Toggle Neo-tree file explorer")
              (mkKeymap "n" "<leader>s" "<cmd>AerialNavToggle<CR>" "Toggle Aerial symbols navigation")
              (mkKeymap "n" "<leader>t" "<cmd>Telescope lsp_document_symbols<CR>" "Document symbols")
              (mkKeymap "i" "jk" "<Esc><cmd>w<CR>" "Exit insert mode and save (Zed-style)")
              (mkKeymap "n" "<C-s>" "<cmd>w<CR>" "Save file")
              (mkKeymap "i" "<C-s>" "<Esc><cmd>w<CR>a" "Save file from insert mode")
              # (mkKeymap "n" "<leader>O" "<cmd>ReloadConfig<CR>" "Reload Neovim config")
              (mkKeymap "n" "<C-d>" "<cmd>lua require('cinnamon').scroll('<C-d>zz')<CR>"
                "Smooth scroll half-page down and center cursor"
              )
              (mkKeymap "n" "<C-u>" "<cmd>lua require('cinnamon').scroll('<C-u>zz')<CR>"
                "Smooth scroll half-page up and center cursor"
              )

              # Window management
              (mkKeymap "n" "<leader>v" "<cmd>vsplit<CR>" "Split window vertically")
              (mkKeymap "n" "<leader>w" "<cmd>bd<CR>" "Close current buffer")

              # Window/Pane navigation (Zed-style)
              (mkKeymap "n" "<C-h>" "<C-w>h" "Move to left split")
              (mkKeymap "n" "<C-j>" "<C-w>j" "Move to bottom split")
              (mkKeymap "n" "<C-k>" "<C-w>k" "Move to top split")
              (mkKeymap "n" "<C-l>" "<C-w>l" "Move to right split")

              # Buffer navigation
              (mkKeymap "n" "H" "<cmd>bprevious<CR>" "Previous buffer")
              (mkKeymap "n" "L" "<cmd>bnext<CR>" "Next buffer")

              # Code actions
              (mkKeymap "n" "<leader>p" "<cmd>lua vim.lsp.buf.format()<CR>" "Format document")

              # Visual mode: move lines up/down
              (mkKeymap "v" "J" ":m '>+1<CR>gv=gv" "Move line down")
              (mkKeymap "v" "K" ":m '<-2<CR>gv=gv" "Move line up")

              # Visual mode: add surrounds (Zed-style)
              (mkKeymap "v" "S" "<Plug>(nvim-surround-visual)" "Add surrounds to selection")

              # Insert mode: navigation without exiting
              (mkKeymap "i" "<M-h>" "<Left>" "Move left in insert mode")
              (mkKeymap "i" "<M-j>" "<Down>" "Move down in insert mode")
              (mkKeymap "i" "<M-k>" "<Up>" "Move up in insert mode")
              (mkKeymap "i" "<M-l>" "<Right>" "Move right in insert mode")
            ];

            # Disable netrw to prevent directory listing on startup
            vim.luaConfigRC.disable-netrw = ''
              vim.g.loaded_netrw = 1
              vim.g.loaded_netrwPlugin = 1
            '';

          };
        };
      });
    };
}
