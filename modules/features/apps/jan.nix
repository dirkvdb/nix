{
  flake.modules.nixos.jan =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.local.apps.jan;
    in
    {
      options.local.apps.jan = {
        enable = lib.mkEnableOption "Install Jan llm desktop app";
      };

      config = lib.mkIf cfg.enable {
        environment.systemPackages = with pkgs; [
          jan
        ];
      };
    };
}
