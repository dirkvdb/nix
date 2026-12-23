{
  config,
  inputs,
  lib,
  mkHome,
  pkgs,
  ...
}:
let
  inherit (config.local) user;
  cfg = config.local.apps.flea;
  mkUserHome = mkHome user.name;
  stateDir = "${user.homeDir}/.local/state/flea";
  jsonFormat = pkgs.formats.json { };
  settingsFile = jsonFormat.generate "flea-ui-settings.json" {
    view = "list";
    pickerView = "list";
    density = "tight";
    columns = [
      "name"
      "size"
      "date"
    ];
    columnsLimit = 3;
    columnWidths = { };
    addressBar = "breadcrumb";
    sort = {
      key = "name";
      reverse = false;
    };
    rememberSort = true;
    rememberViewPerFolder = false;
    folderViews = { };
    dual = {
      paths = [
        user.homeDir
        "~/dev"
      ];
      focus = 0;
      split = 5000;
    };
    foldersFirst = true;
    groupByKind = false;
    hidden = false;
    langMarks = true;
    hiddenLast = false;
    showGitStatus = true;
    highlightToday = false;
    highlightHover = false;
    tabsAsIcons = false;
    emptyFolderOmi = false;
    emptyFolderRotate = false;
    wrapAtEnds = false;
    escapeUp = false;
    openMode = "double";
    clickRename = true;
    openFoldersWhileDragging = false;
    keyHints = false;
    startIn = "home";
    startFolder = "";
    lastPath = user.homeDir;
    lastTabs = {
      paths = [ user.homeDir ];
      index = 0;
    };
    newTab = "current";
    trashAutoEmpty = false;
    trashSweptOn = 0;
    places = {
      favourites =
        lib.optionals config.local.system.dev.enable [
          {
            path = "/work";
            label = "work";
          }
        ]
        ++
          lib.optionals
            (
              (config.local.system.nfs-mounts.enable or false)
              && (config.local.system.nfs-mounts.presets.nas or false)
            )
            [
              {
                path = "/nas";
                label = "nas";
              }
            ];
      showHome = true;
      showRecent = false;
      showNetwork = true;
      showDevices = true;
      showTrash = true;
      driveSize = false;
      trashCount = false;
      showUnmounted = true;
      nearbyHosts = true;
      showTags = false;
      rail = "shown";
      autoHide = false;
      sidebarWidth = 224;
    };
    shelf = {
      enabled = false;
      bar = true;
      rail = "off";
      screenshots = true;
      recordings = true;
      recent = 3;
    };
    preview = {
      column = true;
      loadOn = "automatic";
      thumbnails = "media";
      thumbSize = "xlarge";
      thumbNetwork = true;
      thumbPhone = false;
      thumbUsb = true;
      ctrlZoom = true;
      volume = 100;
      width = 0;
      tracks = [ ];
      wrap = false;
    };
    previewFacts = "compact";
    keys = "default";
    display = {
      textSize.mode = 14;
      hyprlandIcons = true;
    };
    menu.hidden = [
      "delete"
      "openTerminal"
      "openAgent"
      "placeMenu"
      "runScript"
      "moveto"
      "copyto"
      "properties"
      "permissions"
      "copyAs"
      "pasteAs"
      "invertSelection"
      "extThumbs"
      "run"
      "openAsText"
      "dropbox"
      "rclone"
      "toggleLangMarks"
      "actions"
      "print"
    ];
    menuVersion = 1;
    stateVersion = 4;
    updates.autoCheck = false;
    plugins."flea.dropbox".enabled = false;
  };
in
{
  imports = [
    (mkUserHome {
      imports = [ inputs.flea.homeManagerModules.default ];
    })
  ];

  options.local.apps.flea.enable = lib.mkEnableOption "Flea file manager";

  config =
    lib.mkIf (cfg.enable && pkgs.stdenv.hostPlatform.isLinux && (config.local.desktop.enable or false))
      (mkUserHome {
        programs.flea = {
          enable = true;
          package = pkgs.flea;
          portalEnable = true;
          fileManager1Enable = true;
        };

        home.packages = with pkgs; [
          # Flea discovers supported image and video formats via .thumbnailer files.
          ffmpegthumbnailer
          glycin-thumbnailer
          libarchive # Provides bsdtar for archive extraction.
          localsend-cli
        ];

        # Flea writes its UI state here; copy instead of linking the generated settings from the store.
        home.activation.fleaSettings = inputs.home-manager.lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          run ${pkgs.coreutils}/bin/mkdir -p ${lib.escapeShellArg stateDir}
          run ${pkgs.coreutils}/bin/cp --remove-destination --no-preserve=mode ${settingsFile} ${lib.escapeShellArg "${stateDir}/ui.json"}
          run ${pkgs.coreutils}/bin/chmod 600 ${lib.escapeShellArg "${stateDir}/ui.json"}
        '';
      });
}
