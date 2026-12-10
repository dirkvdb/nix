{
  pkgs,
  config,
  options,
  lib,
  mkHome,
  ...
}:
let
  inherit (config.local) user;
  isStandalone = config.local.home-manager.standalone or false;
  isNoctaliaEnabled = config.local.desktop.noctalia.enable or false;
  configName = config.local.home-manager.configName or user.name;
  nhConfigurationName = config.local.system.nix.nh.configurationName or null;
  nhHostArg = lib.optionalString (nhConfigurationName != null) " -H ${nhConfigurationName}";
  hostname = config.local.system.network.hostname or "";

  kernel = config.boot.kernelPackages.kernel;
  kernelOutputs = map (
    output: builtins.unsafeDiscardStringContext (toString kernel.${output})
  ) kernel.outputs;
  pushSystemClosure = pkgs.writeShellScriptBin "nixcfg-push-system" ''
    set -euo pipefail
    system="''${1:-/run/current-system}"
    ${
      if !config.local.system.kernel.native then
        ''exec xilo push admin/nix "$system"''
      else
        ''
          work="$(mktemp -d)"
          trap 'rm -rf "$work"' EXIT
          export LC_ALL=C
          nix-store --query --requisites "$system" | sort -u > "$work/closure"
          printf '%s\n' ${lib.escapeShellArgs kernelOutputs} | sort -u > "$work/kernel-outputs"
          comm -12 "$work/closure" "$work/kernel-outputs" > "$work/excluded"
          if [ ! -s "$work/excluded" ]; then
            echo "Native kernel outputs not found in the system closure; refusing to upload." >&2
            exit 1
          fi

          # Xilo recursively uploads dependencies, so exclude every transitive referrer too.
          xargs -r nix-store --query --referrers-closure < "$work/excluded" | sort -u > "$work/referrers"
          comm -23 "$work/closure" "$work/referrers" > "$work/upload"
          if [ -s "$work/upload" ]; then
            echo "Uploading system dependencies that do not reference the native kernel."
            xilo push admin/nix - < "$work/upload"
          fi
        ''
    }
  '';

  cachePush = lib.optionalString (hostname == "mini" || nhConfigurationName == "dell-workstation") (
    if isStandalone then
      ''&& xilo push admin/nix "$HOME/.local/state/nix/profiles/home-manager"''
    else if pkgs.stdenv.hostPlatform.isDarwin then
      "&& xilo push admin/nix /run/current-system"
    else
      "&& /run/current-system/sw/bin/nixcfg-push-system"
  );
  switchCommand =
    if isStandalone then
      "nix run home-manager/release-26.05 -- switch -b backup --flake ~/nix#${configName}${cachePush}"
    else if pkgs.stdenv.hostPlatform.isDarwin then
      "nh darwin switch ~/nix${nhHostArg}${cachePush}"
    else
      "nh os switch -j2 ~/nix${nhHostArg} && nixcfg-reload${cachePush}";
  pullConfig = "git -C ~/nix pull -r --autostash";
  switchPackage = pkgs.writeShellScriptBin "nixcfg-switch" ''
    ${pullConfig} && ${switchCommand}
  '';
  resetFlakeLock = "git -C ~/nix restore --source=HEAD --staged --worktree -- flake.lock";
  updateCommand = ''
    set -euo pipefail

    action=switch
    commit=false
    usage="Usage: nixcfg-update [--build|--switch] [--commit]"
    for arg in "$@"; do
      case "$arg" in
        --switch) action=switch ;;
        --build) action=build ;;
        --commit) commit=true ;;
        -h|--help)
          echo "$usage"
          echo "Update the configuration and switch (default), or only build it."
          echo "Use --commit to commit flake.lock changes before building."
          exit 0
          ;;
        *)
          echo "$usage" >&2
          exit 2
          ;;
      esac
    done

    ${resetFlakeLock}
    ${lib.optionalString (isStandalone || !pkgs.stdenv.hostPlatform.isDarwin) pullConfig}
    if [ "$commit" = true ]; then
      nix flake update --flake ~/nix --commit-lock-file
    fi
    ${
      if isStandalone then
        ''
          if [ "$action" = build ]; then
            nix run home-manager/release-26.05 -- build --flake ~/nix#${configName}
          else
            ${switchCommand}
          fi
        ''
      else
        ''
          update_flag=--update
          if [ "$commit" = true ]; then
            update_flag=--no-update-lock-file
          fi
          out_link_args=()
          if [ "$action" = build ] && [ -n "''${NIXCFG_UPDATE_OUT_LINK:-}" ]; then
            out_link_args=(--out-link "$NIXCFG_UPDATE_OUT_LINK")
          fi
          nh ${
            if pkgs.stdenv.hostPlatform.isDarwin then "darwin" else "os"
          } "$action" -j2 "$update_flag" "''${out_link_args[@]}" ~/nix${nhHostArg}
          if [ "$action" = switch ]; then
            true ${cachePush}
          fi
        ''
    }
  '';
  updatePackage = pkgs.writeShellScriptBin "nixcfg-update" updateCommand;

  bootCleanup = pkgs.writeShellApplication {
    name = "nixcfg-clean-old-boot";
    runtimeInputs = with pkgs; [
      binutils
      coreutils
      findutils
      gnugrep
    ];
    text = ''
      if [ "''${EUID:-$(id -u)}" -ne 0 ]; then
        exec /run/wrappers/bin/sudo -- "$(readlink -f "$0")" "$@"
      fi

      dry_run=false
      if [ "$#" -eq 1 ] && [ "$1" = "--dry-run" ]; then
        dry_run=true
      elif [ "$#" -ne 0 ]; then
        echo "Usage: nixcfg-clean-old-boot [--dry-run]" >&2
        exit 2
      fi

      esp=${lib.escapeShellArg config.boot.loader.efi.efiSysMountPoint}
      linux_dir="$esp/EFI/Linux"
      nixos_dir="$esp/EFI/nixos"

      if [ ! -d "$linux_dir" ] || [ ! -d "$nixos_dir" ]; then
        echo "Lanzaboote EFI directories were not found below $esp." >&2
        exit 1
      fi

      mapfile -d "" entries < <(
        find "$linux_dir" -maxdepth 1 -type f -name 'nixos-generation-*.efi' -print0
      )
      generations=()
      for entry in "''${entries[@]}"; do
        name="''${entry##*/}"
        if [[ "$name" =~ ^nixos-generation-([0-9]+)- ]]; then
          generations+=("''${BASH_REMATCH[1]}")
        fi
      done

      if [ "''${#generations[@]}" -eq 0 ]; then
        echo "No Lanzaboote kernel entries were found in $linux_dir." >&2
        exit 1
      fi

      mapfile -t generations < <(printf '%s\n' "''${generations[@]}" | sort -nu)
      if [ "''${#generations[@]}" -lt 3 ]; then
        echo "Only ''${#generations[@]} generations are installed; refusing to remove the newest two." >&2
        exit 1
      fi

      delete_count=2
      if [ "''${#generations[@]}" -lt 4 ]; then
        delete_count=1
      fi

      declare -A selected=()
      for ((i = 0; i < delete_count; i++)); do
        selected["''${generations[i]}"]=1
      done

      work="$(mktemp -d)"
      trap 'rm -rf "$work"' EXIT
      declare -A obsolete_artifacts=()
      declare -A retained_artifacts=()
      selected_entries=()

      for entry in "''${entries[@]}"; do
        name="''${entry##*/}"
        [[ "$name" =~ ^nixos-generation-([0-9]+)- ]] || continue
        generation="''${BASH_REMATCH[1]}"

        cp -- "$entry" "$work/input.efi"
        for section in .linux .initrd; do
          dump="$work/''${section#.}"
          rm -f -- "$dump" "$work/output.efi"
          if ! objcopy \
            --dump-section "$section=$dump" \
            "$work/input.efi" "$work/output.efi" 2>/dev/null || [ ! -s "$dump" ]; then
            echo "Could not read $section from $entry; no files were changed." >&2
            exit 1
          fi

          reference="$(tr '\134' '/' < "$dump" | tr -d '\0\r\n')"
          case "$reference" in
            /EFI/nixos/kernel-*.efi|/EFI/nixos/initrd-*.efi)
              artifact="$esp$reference"
              ;;
            *)
              echo "Unexpected EFI artifact path in $entry: $reference" >&2
              exit 1
              ;;
          esac

          if [[ -v "selected[$generation]" ]]; then
            obsolete_artifacts["$artifact"]=1
          else
            retained_artifacts["$artifact"]=1
          fi
        done

        if [[ -v "selected[$generation]" ]]; then
          selected_entries+=("$entry")
        fi
      done

      mapfile -d "" all_files < <(
        find "$linux_dir" -maxdepth 1 -type f -name 'nixos-generation-*' -print0
        find "$nixos_dir" -maxdepth 1 -type f \( -name 'kernel-*' -o -name 'initrd-*' \) -print0
      )

      declare -A delete_files=()
      for entry in "''${selected_entries[@]}"; do
        delete_files["$entry"]=1
      done
      for artifact in "''${!obsolete_artifacts[@]}"; do
        if [[ ! -v "retained_artifacts[$artifact]" ]] && [ -e "$artifact" ]; then
          delete_files["$artifact"]=1
        fi
      done
      while IFS= read -r -d "" temporary; do
        delete_files["$temporary"]=1
      done < <(
        find "$linux_dir" -maxdepth 1 -type f -name 'nixos-generation-*.tmp' -print0
        find "$nixos_dir" -maxdepth 1 -type f \( -name 'kernel-*.tmp' -o -name 'initrd-*.tmp' \) -print0
      )

      list_files_with_dates() {
        local file
        for file in "$@"; do
          stat --format='%y  %n' -- "$file"
        done | sort
      }

      mapfile -t all_files < <(printf '%s\n' "''${all_files[@]}" | sort)
      mapfile -t deletion_plan < <(printf '%s\n' "''${!delete_files[@]}" | sort)

      echo "All Lanzaboote files:"
      list_files_with_dates "''${all_files[@]}"
      echo
      echo "Files that will be deleted:"
      list_files_with_dates "''${deletion_plan[@]}"
      echo

      if [ "$dry_run" = true ]; then
        echo "Dry run only; no files were deleted."
        exit 0
      fi

      read -r -p "Delete these ''${#deletion_plan[@]} files? Type 'yes' to continue: " confirmation
      if [ "$confirmation" != "yes" ]; then
        echo "Cancelled; no files were deleted."
        exit 1
      fi

      rm -f -- "''${deletion_plan[@]}"
      sync -f "$esp"

      echo "Removed ''${#selected_entries[@]} boot entries and $(( ''${#deletion_plan[@]} - ''${#selected_entries[@]} )) other files."
      df -h "$esp" | tail -n 1
    '';
  };

  # Use the chromium package with WideVine support from home-manager config
  chromiumPkg = config.home-manager.users.${user.name}.programs.chromium.package;
  linuxScripts = [
    # convet tabular geospatial files to sqlite format for easier inspection
    (pkgs.writeShellScriptBin "geo-to-sqlite" ''
      set -euo pipefail

      if [ "$#" -ne 1 ]; then
          echo "Usage: geo-to-sqlite <input-file>"
          exit 1
      fi

      input="$1"

      # Strip extension (if any) and add .sqlite
      base="$(basename "$input")"
      dir="$(dirname "$input")"
      name_without_ext="''${base%.*}"
      output="$dir/$name_without_ext.db"

      nix-shell -p gdal --run "ogr2ogr -f SQLite \"$output\" \"$input\""
    '')

    # Terminal launcher script
    (pkgs.writeShellScriptBin "nixcfg-launch-terminal" ''
      exec setsid xdg-terminal-exec -- "$@"
    '')

    # Walker launcher script
    # Note: walker service is auto-started by home-manager with runAsService = true
    (pkgs.writeShellScriptBin "nixcfg-launch-walker" ''
      exec walker --width 644 --maxheight 300 --minheight 300 "$@"
    '')

    (pkgs.writeShellScriptBin "nixcfg-launch-or-focus-webapp" ''
      if (($# == 0)); then
        echo "Usage: nixcfg-launch-or-focus-webapp [window-pattern] [url-and-flags...]"
        exit 1
      fi

      WINDOW_PATTERN="$1"
      shift
      LAUNCH_COMMAND="nixcfg-launch-webapp $@"

      exec nixcfg-launch-or-focus "$WINDOW_PATTERN" "$LAUNCH_COMMAND"
    '')

    (pkgs.writeShellScriptBin "nixcfg-launch-or-focus" ''
      if (($# == 0)); then
        echo "Usage: nixcfg-launch-or-focus [window-pattern] [launch-command]"
        exit 1
      fi

      WINDOW_PATTERN="$1"
      LAUNCH_COMMAND="''${2:- $WINDOW_PATTERN}"
      WINDOW_ADDRESS=$(hyprctl clients -j | jq -r --arg p "$WINDOW_PATTERN" '.[]|select((.class|test("\\b" + $p + "\\b";"i")) or (.title|test("\\b" + $p + "\\b";"i")))|.address' | head -n1)

      if [[ -n $WINDOW_ADDRESS ]]; then
        hyprctl dispatch "hl.dsp.focus({ window = \"address:$WINDOW_ADDRESS\" })"
      else
        eval exec $LAUNCH_COMMAND
      fi
    '')

    # Waybar toggle script
    (pkgs.writeShellScriptBin "nixcfg-toggle-waybar" ''
      if systemctl --user is-active --quiet waybar.service; then
        systemctl --user stop waybar.service
        notify-desktop "Waybar stopped"
      else
        systemctl --user start waybar.service
        notify-desktop "Waybar started"
      fi
    '')

    # Make sure config changes get applied for apps that do not auto-reload
    (pkgs.writeShellScriptBin "nixcfg-reload" ''
      for svc in waybar elephant walker; do
        if systemctl --user cat "$svc.service" &>/dev/null; then
          systemctl --user restart "$svc.service"
        fi
      done
      exit 0
    '')

    (pkgs.writeShellScriptBin "nixcfg-lock-screen" (
      if isNoctaliaEnabled then
        ''
          noctalia msg session lock
        ''
      else
        ''
          hyprlock
        ''
    ))

    # Toggle idle lock
    (pkgs.writeShellScriptBin "nixcfg-toggle-idle" ''
      if systemctl --user is-active --quiet hypridle.service; then
        systemctl --user stop hypridle.service
        notify-desktop "Stop locking computer when idle"
      else
      systemctl --user start hypridle.service
        notify-desktop "Now locking computer when idle"
      fi
    '')

    # Toggle nightlight
    (pkgs.writeShellScriptBin "nixcfg-toggle-nightlight" ''
      if [ "$(sunsetr get transition_mode)" = "geo" ]; then
        sunsetr preset day
        notify-desktop "   Daylight screen temperature"
      else
        sunsetr preset day
        notify-desktop "  Nightlight screen temperature"
      fi
    '')

    # Get current working directory of active terminal
    (pkgs.writeShellScriptBin "nixcfg-cmd-terminal-cwd" ''
      # Go from current active terminal to its child shell process and run cwd there
      terminal_pid=$(${pkgs.hyprland}/bin/hyprctl activewindow | ${pkgs.gawk}/bin/awk '/pid:/ {print $2}')
      shell_pid=$(${pkgs.procps}/bin/pgrep -P "$terminal_pid" | ${pkgs.coreutils}/bin/tail -n1)

      if [[ -n $shell_pid ]]; then
        cwd=$(${pkgs.coreutils}/bin/readlink -f "/proc/$shell_pid/cwd" 2>/dev/null)

        if [[ -d $cwd ]]; then
          echo "$cwd"
        else
          echo "$HOME"
        fi
      else
        echo "$HOME"
      fi
    '')

    (pkgs.writeShellScriptBin "nixcfg-gpu-usage" ''
      # Try NVIDIA first
      if command -v nvidia-smi &>/dev/null; then
          percent=$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>/dev/null | head -1 | tr -d ' ')
          if [[ -n "$percent" && "$percent" =~ ^[0-9]+$ ]]; then
              printf '{"text":"%d","tooltip":"GPU %d%%","percentage":%d}' "$percent" "$percent" "$percent"
              exit 0
          fi
      fi

      # Fall back to AMD sysfs (find the first card with gpu_busy_percent)
      for card in /sys/class/drm/card*/device/gpu_busy_percent; do
          if [[ -r "$card" ]]; then
              percent=$(<"$card")
              printf '{"text":"%d","tooltip":"GPU %d%%","percentage":%d}' "$percent" "$percent" "$percent"
              exit 0
          fi
      done

      exit 1
    '')

    (pkgs.writeShellScriptBin "nixcfg-gpu-memory" ''
      # Try NVIDIA first
      if command -v nvidia-smi &>/dev/null; then
          read -r used_mib total_mib < <(nvidia-smi --query-gpu=memory.used,memory.total --format=csv,noheader,nounits 2>/dev/null | head -1 | tr -d ' ' | tr ',' ' ')
          if [[ -n "$used_mib" && "$used_mib" =~ ^[0-9]+$ ]]; then
              used=$(( used_mib * 10 / 1024 ))
              total=$(( total_mib * 10 / 1024 ))
              percentage=$(( used_mib * 100 / total_mib ))
              awk -v pct="$percentage" -v used="$used" -v total="$total" \
                'BEGIN {printf "{\"text\":\"%d\",\"tooltip\":\"%.1fGiB / %.1fGiB used\",\"percentage\":%d}", pct, used/10, total/10, pct}'
              exit 0
          fi
      fi

      # Fall back to AMD sysfs (find the first card with VRAM info)
      for card_dir in /sys/class/drm/card*/device; do
          GPU_TOTAL_MEM="$card_dir/mem_info_vram_total"
          GPU_USED_MEM="$card_dir/mem_info_vram_used"
          if [[ -r "$GPU_TOTAL_MEM" ]]; then
              total_bytes=$(<"$GPU_TOTAL_MEM")
              used_bytes=$(<"$GPU_USED_MEM")

              total_mib=$(( total_bytes / 1024 / 1024 ))
              used_mib=$(( used_bytes / 1024 / 1024 ))
              total=$(( total_mib * 10 / 1024 ))
              used=$(( used_mib * 10 / 1024 ))

              percentage=$(( used_bytes * 100 / total_bytes ))

              awk -v pct="$percentage" -v used="$used" -v total="$total" \
                'BEGIN {printf "{\"text\":\"%d\",\"tooltip\":\"%.1fGiB / %.1fGiB used\",\"percentage\":%d}", pct, used/10, total/10, pct}'
              exit 0
          fi
      done

      exit 1
    '')

    (pkgs.writeShellScriptBin "nixcfg-cmd-share" ''
      if (($# == 0)); then
        echo "Usage: nixcfg-cmd-share [clipboard|file|folder]"
        exit 1
      fi

      MODE="$1"
      shift

      if [[ $MODE == "clipboard" ]]; then
        TEMP_FILE=$(mktemp --suffix=.txt)
        wl-paste >"$TEMP_FILE"
        FILES="$TEMP_FILE"
      else
        if (($# > 0)); then
          FILES="$*"
        else
          if [[ $MODE == "folder" ]]; then
            # Pick a single folder from home directory
            FILES=$(find "$HOME" -type d 2>/dev/null | fzf)
          else
            # Pick one or more files from home directory
            FILES=$(find "$HOME" -type f 2>/dev/null | fzf --multi)
          fi
          [ -z "$FILES" ] && exit 0
        fi
      fi

      # Run LocalSend in its own systemd service (detached from terminal)
      # Convert newline-separated files to space-separated arguments
      if [[ $MODE != "clipboard" ]] && echo "$FILES" | grep -q $'\n'; then
        # Multiple files selected - convert newlines to array
        readarray -t FILE_ARRAY <<<"$FILES"
        systemd-run --user --quiet --collect localsend_app --headless send "''${FILE_ARRAY[@]}"
      else
        # Single file or clipboard mode
        systemd-run --user --quiet --collect localsend_app --headless send "$FILES"
      fi

      # Note: Temporary file will remain until system cleanup for clipboard mode
      # This ensures the file content is available for the LocalSend GUI

      exit 0
    '')

    (pkgs.writeShellScriptBin "nixcfg-cmd-screenshot" ''
      [[ -f ~/.config/user-dirs.dirs ]] && source ~/.config/user-dirs.dirs
      OUTPUT_DIR="''${NIXCFG_SCREENSHOT_DIR:-''${XDG_PICTURES_DIR:-$HOME/Pictures}}"

      if [[ ! -d "$OUTPUT_DIR" ]]; then
        notify-desktop "Screenshot directory does not exist: $OUTPUT_DIR" -u critical -t 3000
        exit 1
      fi

      pkill slurp && exit 0

      MODE="''${1:-smart}"
      PROCESSING="''${2:-slurp}"

      get_rectangles() {
        local active_workspace=$(hyprctl monitors -j | jq -r '.[] | select(.focused == true) | .activeWorkspace.id')
        hyprctl monitors -j | jq -r --arg ws "$active_workspace" '.[] | select(.activeWorkspace.id == ($ws | tonumber)) | "\(.x),\(.y) \((.width / .scale) | floor)x\((.height / .scale) | floor)"'
        hyprctl clients -j | jq -r --arg ws "$active_workspace" '.[] | select(.workspace.id == ($ws | tonumber)) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"'
      }

      # Select based on mode
      case "$MODE" in
        region)
          wayfreeze & PID=$!
          sleep .1
          SELECTION=$(slurp 2>/dev/null)
          kill $PID 2>/dev/null
          ;;
        windows)
          wayfreeze & PID=$!
          sleep .1
          SELECTION=$(get_rectangles | slurp -r 2>/dev/null)
          kill $PID 2>/dev/null
          ;;
        fullscreen)
          SELECTION=$(hyprctl monitors -j | jq -r '.[] | select(.focused == true) | "\(.x),\(.y) \((.width / .scale) | floor)x\((.height / .scale) | floor)"')
          ;;
        smart|*)
          RECTS=$(get_rectangles)
          wayfreeze & PID=$!
          sleep .1
          SELECTION=$(echo "$RECTS" | slurp 2>/dev/null)
          kill $PID 2>/dev/null

          # If the selction area is L * W < 20, we'll assume you were trying to select whichever
          # window or output it was inside of to prevent accidental 2px snapshots
          if [[ "$SELECTION" =~ ^([0-9]+),([0-9]+)[[:space:]]([0-9]+)x([0-9]+)$ ]]; then
            if (( ''${BASH_REMATCH[3]} * ''${BASH_REMATCH[4]} < 20 )); then
              click_x="''${BASH_REMATCH[1]}"
              click_y="''${BASH_REMATCH[2]}"

              while IFS= read -r rect; do
                if [[ "$rect" =~ ^([0-9]+),([0-9]+)[[:space:]]([0-9]+)x([0-9]+) ]]; then
                  rect_x="''${BASH_REMATCH[1]}"
                  rect_y="''${BASH_REMATCH[2]}"
                  rect_width="''${BASH_REMATCH[3]}"
                  rect_height="''${BASH_REMATCH[4]}"

                  if (( click_x >= rect_x && click_x < rect_x+rect_width && click_y >= rect_y && click_y < rect_y+rect_height )); then
                    SELECTION="''${rect_x},''${rect_y} ''${rect_width}x''${rect_height}"
                    break
                  fi
                fi
              done <<< "$RECTS"
            fi
          fi
          ;;
      esac

      [ -z "$SELECTION" ] && exit 0

      if [[ $PROCESSING == "slurp" ]]; then
      grim -g "$SELECTION" - |
        satty --filename - \
          --output-filename "$OUTPUT_DIR/screenshot-$(date +'%Y-%m-%d_%H-%M-%S').png" \
          --early-exit \
          --actions-on-enter save-to-clipboard \
          --save-after-copy \
          --copy-command 'wl-copy'
      else
        grim -g "$SELECTION" - | wl-copy
      fi
    '')

    (pkgs.writeShellScriptBin "nixcfg-cmd-screenrecord" ''
      [[ -f ~/.config/user-dirs.dirs ]] && source ~/.config/user-dirs.dirs
      OUTPUT_DIR="''${NIXCFG_SCREENRECORD_DIR:-''${XDG_VIDEOS_DIR:-$HOME/videos}}"

      if [[ ! -d "$OUTPUT_DIR" ]]; then
        mkdir -p "$OUTPUT_DIR" || {
          notify-desktop "Screenrecord directory does not exist: $OUTPUT_DIR" -u critical -t 3000
          exit 1
        }
      fi

      # Check if already recording - if so, stop it
      if pkill -SIGINT wf-recorder; then
        notify-desktop "Screen recording stopped" -t 2000
        exit 0
      fi

      # Cancel any pending slurp selection
      pkill slurp && exit 0

      MODE="''${1:-region}"
      WITH_AUDIO=false
      WITH_WEBCAM=false

      shift || true
      while [[ $# -gt 0 ]]; do
        case "$1" in
          --with-audio) WITH_AUDIO=true ;;
          --with-webcam) WITH_WEBCAM=true ;;
        esac
        shift
      done

      OUTPUT_FILE="$OUTPUT_DIR/screenrecord-$(date +'%Y-%m-%d_%H-%M-%S').mp4"

      # Build wf-recorder command
      CMD="wf-recorder -f \"$OUTPUT_FILE\""

      if [[ "$WITH_AUDIO" == "true" ]]; then
        # Use default PulseAudio/PipeWire source
        CMD="$CMD --audio"
      fi

      case "$MODE" in
        region)
          SELECTION=$(slurp 2>/dev/null)
          [ -z "$SELECTION" ] && exit 0
          CMD="$CMD -g \"$SELECTION\""
          ;;
        output)
          # Get the focused monitor
          MONITOR=$(hyprctl monitors -j | jq -r '.[] | select(.focused == true) | .name')
          CMD="$CMD -o \"$MONITOR\""
          ;;
      esac

      notify-desktop "Screen recording started" "Press Super+Alt+5 again to stop" -t 2000

      # Run wf-recorder
      eval $CMD

      notify-desktop "Screen recording saved" "$OUTPUT_FILE" -t 3000
    '')

    (pkgs.writeShellScriptBin "nixcfg-powerprofiles-list" ''
      powerprofilesctl list |
        awk '/^\s*[* ]\s*[a-zA-Z0-9\-]+:$/ { gsub(/^[*[:space:]]+|:$/,""); print }' |
        tac
    '')

    # Menu launcher
    (pkgs.writeShellScriptBin "nixcfg-menu" ''
      # Set to true when going directly to a submenu, so we can exit directly
      BACK_TO_EXIT=false

      back_to() {
        local parent_menu="$1"

        if [[ "$BACK_TO_EXIT" == "true" ]]; then
          exit 0
        elif [[ -n "$parent_menu" ]]; then
          "$parent_menu"
        else
          show_main_menu
        fi
      }

      menu() {
        local prompt="$1"
        local options="$2"
        local extra="$3"
        local preselect="$4"

        read -r -a args <<<"$extra"

        if [[ -n "$preselect" ]]; then
          local index
          index=$(echo -e "$options" | grep -nxF "$preselect" | cut -d: -f1)
          if [[ -n "$index" ]]; then
            args+=("-c" "$index")
          fi
        fi

        echo -e "$options" | nixcfg-launch-walker --dmenu --width 295 --minheight 1 --maxheight 600 -p "$prompt..." "''${args[@]}" 2>/dev/null
      }

      terminal() {
        xdg-terminal-exec --app-id=NixCfg -- "$@"
      }

      present_terminal() {
        nixcfg-launch-floating-terminal-with-presentation $1
      }

      open_in_editor() {
        notify-desktop "Editing config file" "$1"
        nixcfg-launch-editor "$1"
      }

      show_trigger_menu() {
        case $(menu "Trigger" "  Capture\n  Share\n󰔎  Toggle") in
        *Capture*) show_capture_menu ;;
        *Share*) show_share_menu ;;
        *Toggle*) show_toggle_menu ;;
        *) show_main_menu ;;
        esac
      }

      show_capture_menu() {
        case $(menu "Capture" "  Screenshot\n  Screenrecord\n󰃉  Color") in
        *Screenshot*) show_screenshot_menu ;;
        *Screenrecord*) show_screenrecord_menu ;;
        *Color*) pkill hyprpicker || hyprpicker -a ;;
        *) show_trigger_menu ;;
        esac
      }

      show_screenshot_menu() {
        case $(menu "Screenshot" "  Snap with Editing\n  Straight to Clipboard") in
        *Editing*) nixcfg-cmd-screenshot smart ;;
        *Clipboard*) nixcfg-cmd-screenshot smart clipboard ;;
        *) show_capture_menu ;;
        esac
      }

      show_screenrecord_menu() {
        case $(menu "Screenrecord" "  Region\n  Region + Audio\n  Display\n  Display + Audio\n  Display + Webcam") in
        *"Region + Audio"*) nixcfg-cmd-screenrecord region --with-audio ;;
        *Region*) nixcfg-cmd-screenrecord ;;
        *"Display + Audio"*) nixcfg-cmd-screenrecord output --with-audio ;;
        *"Display + Webcam"*) nixcfg-cmd-screenrecord output --with-audio --with-webcam ;;
        *Display*) nixcfg-cmd-screenrecord output ;;
        *) back_to show_capture_menu ;;
        esac
      }

      show_setup_power_menu() {
        profile=$(menu "Power Profile" "$(nixcfg-powerprofiles-list)" "" "$(powerprofilesctl get)")

        if [[ "$profile" == "CNCLD" || -z "$profile" ]]; then
          back_to show_setup_menu
        else
          powerprofilesctl set "$profile"
        fi
      }

      show_share_menu() {
        case $(menu "Share" "  Clipboard\n  File \n  Folder") in
        *Clipboard*) terminal bash -c "nixcfg-cmd-share clipboard" ;;
        *File*) terminal bash -c "nixcfg-cmd-share file" ;;
        *Folder*) terminal bash -c "nixcfg-cmd-share folder" ;;
        *) back_to show_trigger_menu ;;
        esac
      }

      show_toggle_menu() {
        case $(menu "Toggle" "󱄄  Screensaver\n󰔎  Nightlight\n󱫖  Idle Lock\n󰍜  Top Bar") in
        *Screensaver*) nixcfg-toggle-screensaver ;;
        *Nightlight*) nixcfg-toggle-nightlight ;;
        *Idle*) nixcfg-toggle-idle ;;
        *Bar*) nixcfg-toggle-waybar ;;
        *) show_trigger_menu ;;
        esac
      }

      show_system_menu() {
        case $(menu "System" "  Lock\n󰍃  Logout\n󰤄  Suspend\n󰜉  Restart\n󰐥  Shutdown") in
        *Lock*) nixcfg-lock-screen ;;
        *Logout*) uwsm stop ;;
        *Suspend*) systemctl suspend ;;
        *Restart*) systemctl reboot ;;
        *Shutdown*) systemctl poweroff ;;
        *) back_to show_main_menu ;;
        esac
      }

      show_main_menu() {
        go_to_menu "$(menu "Go" "󰀻  Apps\n󱓞  Trigger\n  System")"
      }

      go_to_menu() {
        case "''${1,,}" in
        *apps*) walker -p "Launch..." ;;
        *trigger*) show_trigger_menu ;;
        *share*) show_share_menu ;;
        *power*) show_setup_power_menu ;;
        *screenshot*) show_screenshot_menu ;;
        *screenrecord*) show_screenrecord_menu ;;
        *system*) show_system_menu ;;
        esac
      }

      if [[ -n "$1" ]]; then
        BACK_TO_EXIT=true
        go_to_menu "$1"
      else
        show_main_menu
      fi
    '')
  ]
  ++ lib.optionals (config.local.desktop.enable or false) [
    (pkgs.writeShellScriptBin "nixcfg-launch-webapp" ''
      exec setsid ${chromiumPkg}/bin/chromium --app="$1" "''${@:2}"
    '')
  ];
in
{
  config = lib.mkMerge [
    (mkHome user.name {
      home.packages = [
        switchPackage
        updatePackage
      ]
      ++ lib.optionals (pkgs.stdenv.hostPlatform.isLinux && !isStandalone) linuxScripts;
    })
    (lib.optionalAttrs (lib.hasAttrByPath [ "boot" "kernelPackages" ] options) {
      # The scheduled upload runs this helper from the unactivated system build.
      environment.systemPackages = [
        pushSystemClosure
      ]
      ++ lib.optionals config.boot.lanzaboote.enable [ bootCleanup ];
    })
  ];
}
