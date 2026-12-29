{
  flake.modules.generic.aichat =
    {
      lib,
      config,
      mkHome,
      ...
    }:
    let
      inherit (config.local) user;
      cfg = config.local.apps.aichat;
      npuCfg = config.hardware.amd-npu or { };
      lemonadePort = (npuCfg.lemonade or { }).port or 13305;
      mkUserHome = mkHome user.name;
    in
    {
      options.local.apps.aichat = {
        enable = lib.mkEnableOption "aichat AI chat tool";

        lemonade.models = lib.mkOption {
          type = lib.types.listOf lib.types.attrs;
          default = [
            {
              name = "qwen3.5-9b-FLM";
              supports_vision = true;
              supports_function_calling = true;
            }

            {
              name = "qwen4-dflash2-35b-a3b-FLM";
              max_input_tokens = 131072;
              supports_vision = true;
              supports_function_calling = true;
            }
            {
              name = "Qwen4-35B-A3B";
              supports_function_calling = true;
            }
            {
              name = "Qwen4-35B-A3B-GGUF-UD-Q6_K_XL";
              supports_function_calling = true;
            }
          ];
          description = "Models to expose from the local lemonade server.";
        };
      };

      config = lib.mkIf cfg.enable (mkUserHome {
        programs.aichat = {
          enable = true;
          settings = {
            model = "lemonade:qwen4-dflash2-35b-a3b-FLM";
            clients = [
              {
                type = "openai-compatible";
                name = "lemonade";
                api_base = "http://mini.fritz.box:${toString lemonadePort}/api/v0";
                models = cfg.lemonade.models;
              }
            ];
          };
        };

        home.shellAliases.ai = "aichat --model lemonade:qwen4-dflash2-35b-a3b-FLM";
        home.shellAliases.aiai = "aichat --model lemonade:Qwen4-35B-A3B";

      });
    };
}
