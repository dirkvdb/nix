{
  flake.modules.generic.webapps =
    {
      lib,
      config,
      mkHome,
      ...
    }:
    let
      inherit (config.local) user;
      mkUserHome = mkHome user.name;
      isHeadless = config.local.headless;
    in
    let
      mkWebApp =
        {
          name,
          url,
          comment ? "",
          icon ? null,
          extraArgs ? [ ],
        }:
        let
          desktopName = lib.toLower name;
          iconPath = if icon != null then icon else desktopName;
          argsStr = lib.concatStringsSep " " extraArgs;
          execLine = "nixcfg-launch-webapp \"${url}\"" + lib.optionalString (extraArgs != [ ]) " ${argsStr}";
        in
        {
          "applications/${desktopName}.desktop" = {
            text = ''
              [Desktop Entry]
              Version=1.0
              Name=${name}
              Comment=${comment}
              Exec=${execLine}
              Terminal=false
              Type=Application
              Icon=${iconPath}
              StartupNotify=true
            '';
          };
        };
    in
    {
      config = lib.mkIf (!isHeadless) (mkUserHome {
        xdg.dataFile = lib.mkMerge [
          {

            "icons/hicolor/256x256/apps/youtube.png".source = ./webapps/icons/youtube.png;
            "icons/hicolor/256x256/apps/gmail.png".source = ./webapps/icons/gmail.png;
            "icons/hicolor/256x256/apps/outlook.png".source = ./webapps/icons/outlook.png;
            "icons/hicolor/256x256/apps/slack.png".source = ./webapps/icons/slack.png;
          }

          (mkWebApp {
            name = "YouTube";
            url = "https://youtube.com/";
            icon = "youtube";
          })

          (mkWebApp {
            name = "Gmail";
            url = "https://mail.google.com/";
            icon = "gmail";
          })

          (mkWebApp {
            name = "Outlook";
            url = "https://outlook.office365.com/";
            icon = "outlook";
            extraArgs = [ "--restore-last-session" ];
          })
        ];
      });
    };
}
