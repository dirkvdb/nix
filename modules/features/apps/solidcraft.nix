{
  flake.modules.nixos.solidcraft =
    {
      lib,
      config,
      unstablePkgs,
      llmAgentsPkgs,
      ...
    }:
    let
      cfg = config.local.apps.solidcraft;
    in
    {
      options.local.apps.solidcraft.enable = lib.mkEnableOption "Solidcraft CAD application";

      config = lib.mkIf cfg.enable {
        environment.systemPackages = [
          unstablePkgs.solidcraft
          llmAgentsPkgs.codex-acp # Discovered on PATH by SolidCraft's Agent panel.
        ];
        local.apps.mcp.solidcraft.enable = lib.mkDefault true;
      };
    };
}
