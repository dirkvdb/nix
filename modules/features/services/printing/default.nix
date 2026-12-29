{
  flake.modules.nixos.printing =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.local.services.printing;
    in
    {
      options.local.services.printing = {
        enable = lib.mkEnableOption "Enable printing with CUPS";
      };

      config = lib.mkIf cfg.enable {
        services.printing = {
          enable = true;

          drivers = [
            (pkgs.linkFarm "drivers" [

              {
                name = "share/cups/model/HP/HP-LaserJet-MFP-M426fdw.ppd";
                path = ./printers/HP-LaserJet-MFP-M426fdw.ppd;
              }
            ])
            pkgs.gutenprint
            pkgs.hplip
          ];
        };

        hardware.printers = {
          ensureDefaultPrinter = "HP-LaserJet-MFP-M426fdw";
          ensurePrinters = [
            {
              name = "HP-LaserJet-MFP-M426fdw";
              location = "Office";
              deviceUri = "ipp://10.10.0.60/ipp/print";
              model = "HP/HP-LaserJet-MFP-M426fdw.ppd";
              ppdOptions = {
                InputSlot = "Tray2";
              };
            }
          ];
        };

        programs.system-config-printer.enable = true;
      };
    };
}
