{
  getSystem,
  inputs,
  ...
}: {
  flake.nixosModules.systemDesktopNiri = {
    config,
    lib,
    pkgs,
    username,
    ...
  }: let
    cfg = config.defaults.niri;
    systemConfig = getSystem pkgs.stdenv.hostPlatform.system;
  in {
    imports = [
      ./_login.nix
      ./_gtk.nix
    ];

    options.defaults.niri = {
      enable = lib.mkEnableOption "niri desktop";

      package = lib.mkOption {
        type = lib.types.package;
        default = systemConfig.packages.niri;
        readOnly = true;
        description = "Wrapped niri package used by this desktop module.";
      };

      workspaces = lib.mkOption {
        type = lib.types.submodule {
          options = lib.genAttrs (map toString (lib.range 1 10)) (number: {
            output = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Output for workspace ${number}.";
            };
          });
        };
        default = {};
        description = "Named niri workspace placement.";
      };

      extraConfig = lib.mkOption {
        type = lib.types.lines;
        default = "";
        description = "Host-specific niri KDL appended to the generated config.";
      };

      kanshi.profiles = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              config = lib.mkOption {
                type = lib.types.lines;
                default = "";
                description = "Kanshi profile directives.";
              };
            };
          }
        );
        default = {};
        description = "Kanshi profiles started with the niri session.";
      };
    };

    config = lib.mkIf cfg.enable {
      programs.niri = {
        enable = true;
        package = cfg.package.wrap {
          "config.kdl".content = lib.mkAfter ''
            ${cfg.extraConfig}

            // Workspaces
            ${lib.concatStringsSep "\n" (
              map (
                number: let
                  output = cfg.workspaces.${number}.output;
                in
                  if output == null
                  then ''
                    workspace "${number}"
                  ''
                  else ''
                    workspace "${number}" {
                        open-on-output "${output}"
                    }
                  ''
              ) (map toString (lib.range 1 10))
            )}
          '';
        };
      };

      systemd.user.services.kanshi = lib.mkIf (cfg.kanshi.profiles != {}) {
        description = "Dynamic output configuration";
        wantedBy = ["graphical-session.target"];
        partOf = ["graphical-session.target"];
        after = ["graphical-session.target"];

        serviceConfig = let
          kanshiConfig = pkgs.writeText "kanshi-config" ''
            ${lib.concatStringsSep "\n" (
              lib.mapAttrsToList (name: profile: ''
                profile ${builtins.toJSON name} {
                ${profile.config}
                }
              '')
              cfg.kanshi.profiles
            )}
          '';
        in {
          ExecStart = "${pkgs.kanshi}/bin/kanshi -c ${kanshiConfig}";
          Restart = "on-failure";
        };
      };

      systemd.user.services.noctalia-shell = {
        description = "Noctalia shell";
        wantedBy = ["graphical-session.target"];
        partOf = ["graphical-session.target"];
        after = [
          "graphical-session.target"
          "niri.service"
        ];
        environment = {
          XDG_DATA_HOME = "%h/.local/share";
          XDG_DATA_DIRS = "%h/.nix-profile/share:/run/current-system/sw/share";
        };
        path = [
          "%h/.nix-profile"
          config.system.path
          pkgs.bash
          pkgs.systemd
        ];

        serviceConfig = {
          ExecStart = lib.getExe systemConfig.packages.noctalia-shell;
          Restart = "on-failure";
          RestartSec = "2s";
        };
      };

      environment.systemPackages = [
        cfg.package
        pkgs.bibata-cursors
        pkgs.kanshi
        pkgs.wl-mirror
        pkgs.xwayland-satellite
        pkgs.tuigreet
      ];

      services.seatd.enable = true;
      users.users.${username}.extraGroups = ["seat"];

      xdg.portal = {
        enable = true;
        extraPortals = [pkgs.xdg-desktop-portal-gnome];
        config.common.default = ["gnome"];
      };
    };
  };

  perSystem = {
    pkgs,
    lib,
    system,
    ...
  }: let
    isX86Linux = system == "x86_64-linux";

    open-terminal = pkgs.writeShellScriptBin "niri-open-terminal" ''
      focused_pid="$(${lib.getExe pkgs.niri} msg --json focused-window 2>/dev/null | ${lib.getExe pkgs.jq} -r '.pid // empty' 2>/dev/null || true)"

      if [ -n "$focused_pid" ]; then
        kitty_to="unix:@mimonixos-kitty-$focused_pid"
        focused_window_json="$(${lib.getExe pkgs.kitty} @ --to "$kitty_to" ls --match state:focused 2>/dev/null || true)"
        local_cwd="$(printf '%s\n' "$focused_window_json" | ${lib.getExe pkgs.jq} -r '
          [
            .[]?.tabs[]?.windows[]?
            | select(.is_focused == true)
            | .cwd // empty
          ][0] // empty
        ')"

        if [ -n "$local_cwd" ] && [ -d "$local_cwd" ]; then
          ${lib.getExe pkgs.kitty} @ --to "$kitty_to" launch --type=os-window --cwd="$local_cwd" >/dev/null 2>&1 && exit 0
        fi
      fi

      exec ${lib.getExe pkgs.kitty} --directory "$HOME"
    '';

    move-workspace-group = pkgs.writeShellScriptBin "niri-move-workspace-group" ''
      direction="''${1:-}"
      shift || true

      case "$direction" in
        left|right) ;;
        *)
          echo "Usage: niri-move-workspace-group <left|right> <workspace>..." >&2
          exit 64
          ;;
      esac

      workspaces_json="$(${lib.getExe pkgs.niri} msg --json workspaces)"
      focused_workspace_id="$(printf '%s\n' "$workspaces_json" | ${lib.getExe pkgs.jq} -r '.[] | select(.is_focused) | .id // empty')"

      focus_workspace_id() {
        printf '{"Action":{"FocusWorkspace":{"reference":{"Id":%s}}}}\n' "$1" \
          | ${lib.getExe pkgs.socat} - "UNIX-CONNECT:$NIRI_SOCKET" >/dev/null
      }

      target_index=1
      for workspace in "$@"; do
        workspace_id="$(printf '%s\n' "$workspaces_json" | ${lib.getExe pkgs.jq} -r --arg name "$workspace" '.[] | select(.name == $name) | .id // empty')"

        if [ -n "$workspace_id" ] \
          && focus_workspace_id "$workspace_id" \
          && ${lib.getExe pkgs.niri} msg action "move-workspace-to-monitor-$direction"; then
          ${lib.getExe pkgs.niri} msg action move-workspace-to-index "$target_index"
          target_index=$((target_index + 1))
        fi
      done

      if [ -n "$focused_workspace_id" ]; then
        focus_workspace_id "$focused_workspace_id"
      fi
    '';

    noctalia = "${noctalia-shell}/bin/noctalia-shell";
    noctalia-shell = inputs.nix-wrapper-modules.wrappers.noctalia-shell.wrap {
      inherit pkgs;

      # , noctalia-shell ipc call state all | jq .settings > noctalia-settings.json
      settings = lib.fromJSON (lib.readFile ./noctalia-settings.json);
      colors = lib.fromJSON (lib.readFile ./noctalia-colors.json);
      preInstalledPlugins.polkit-agent = {
        src = "${inputs.noctalia-plugins}/polkit-agent";
        sourceUrl = "https://github.com/noctalia-dev/noctalia-plugins";
      };
      preInstalledPlugins.timer = {
        src = "${inputs.noctalia-plugins}/timer";
        sourceUrl = "https://github.com/noctalia-dev/noctalia-plugins";
      };
    };

    niri = inputs.nix-wrapper-modules.wrappers.niri.wrap {
      inherit pkgs;

      "config.kdl".content = ''
        layout {
            background-color "#000000"

            gaps 12
            center-focused-column "never"

            focus-ring {
                width 3
                active-color "#7fc8ff"
                inactive-color "#505050"
            }

            border {
                off
            }
        }

        prefer-no-csd

        cursor {
            xcursor-theme "Bibata-Modern-Ice"
            xcursor-size 24
        }

        input {
            keyboard {
                xkb {
                    layout "pl"
                    options "caps:escape"
                }
            }

            touchpad {
                drag true
                drag-lock
                natural-scroll
                accel-speed 0.2
                accel-profile "adaptive"
                scroll-method "two-finger"
                scroll-factor 0.8
                tap-button-map "left-right-middle"
                click-method "clickfinger"
                middle-emulation
            }

            mouse {
                accel-speed -0.5
                accel-profile "flat"
            }
        }

        clipboard {
            disable-primary
        }

        environment {
            NIXOS_OZONE_WL "1"
            ELECTRON_OZONE_PLATFORM_HINT "auto"
        }

        spawn-sh-at-startup "${lib.getExe' pkgs.systemd "systemctl"} --user import-environment DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_ID XDG_SESSION_TYPE NIRI_SOCKET PATH XDG_DATA_DIRS"
        spawn-sh-at-startup "sleep 2 && ${lib.getExe pkgs.brave}"
        spawn-sh-at-startup "sleep 2 && ${lib.getExe pkgs.signal-desktop}"
        spawn-sh-at-startup "sleep 2 && ${lib.getExe pkgs.discord}"

        xwayland-satellite {
            path "${lib.getExe pkgs.xwayland-satellite}"
        }

        hotkey-overlay {
            skip-at-startup
        }

        window-rule {
            open-maximized true
        }

        window-rule {
            match app-id=r#"^kitty$"#
            open-maximized false
            default-column-width { proportion 0.5; }
        }

        window-rule {
            // Match bitwarden extenstion
            // <brave prefix>-<extension id>-<profile name>
            match app-id=r#"^brave-nngceckbapebfimnlniiiahkandclblb-.*$"#

            open-focused true
            open-floating true
            default-column-width { fixed 448; }
            default-window-height { fixed 620; }
        }

        window-rule {
            match at-startup=true app-id=r#"^brave-browser$"#
            open-on-workspace "1"
        }

        window-rule {
            match at-startup=true app-id=r#"^signal$"#
            open-on-workspace "6"
        }

        window-rule {
            match at-startup=true app-id=r#"^discord$"#
            open-on-workspace "7"
        }

        binds {
            Mod+Shift+Slash { show-hotkey-overlay; }

            Mod+1 { focus-workspace "1"; }
            Mod+2 { focus-workspace "2"; }
            Mod+3 { focus-workspace "3"; }
            Mod+4 { focus-workspace "4"; }
            Mod+5 { focus-workspace "5"; }
            Mod+6 { focus-workspace "6"; }
            Mod+7 { focus-workspace "7"; }
            Mod+8 { focus-workspace "8"; }
            Mod+9 { focus-workspace "9"; }
            Mod+0 { focus-workspace "10"; }

            Mod+Ctrl+1 { move-column-to-workspace "1"; }
            Mod+Ctrl+2 { move-column-to-workspace "2"; }
            Mod+Ctrl+3 { move-column-to-workspace "3"; }
            Mod+Ctrl+4 { move-column-to-workspace "4"; }
            Mod+Ctrl+5 { move-column-to-workspace "5"; }
            Mod+Ctrl+6 { move-column-to-workspace "6"; }
            Mod+Ctrl+7 { move-column-to-workspace "7"; }
            Mod+Ctrl+8 { move-column-to-workspace "8"; }
            Mod+Ctrl+9 { move-column-to-workspace "9"; }
            Mod+Ctrl+0 { move-column-to-workspace "10"; }


            Mod+T hotkey-overlay-title="Open a Terminal" { spawn "${lib.getExe open-terminal}"; }
            Mod+D hotkey-overlay-title="Run an Application" { spawn "${noctalia}" "ipc" "call" "launcher" "toggle"; }
            Mod+Shift+O repeat=false { toggle-overview; }

            XF86AudioPlay { spawn "${noctalia}" "ipc" "call" "media" "playPause"; }
            XF86AudioStop { spawn "${noctalia}" "ipc" "call" "media" "stop"; }
            XF86AudioNext { spawn "${noctalia}" "ipc" "call" "media" "next"; }
            XF86AudioPrev { spawn "${noctalia}" "ipc" "call" "media" "previous"; }
            XF86AudioForward { spawn "${noctalia}" "ipc" "call" "media" "seekRelative" "10"; }
            XF86AudioRewind { spawn "${noctalia}" "ipc" "call" "media" "seekRelative" "-10"; }

            XF86AudioRaiseVolume { spawn "${noctalia}" "ipc" "call" "volume" "increase"; }
            XF86AudioLowerVolume { spawn "${noctalia}" "ipc" "call" "volume" "decrease"; }
            XF86AudioMute { spawn "${noctalia}" "ipc" "call" "volume" "muteOutput"; }
            XF86AudioMicMute { spawn "${noctalia}" "ipc" "call" "volume" "muteInput"; }

            XF86MonBrightnessUp { spawn "${noctalia}" "ipc" "call" "brightness" "increase"; }
            XF86MonBrightnessDown { spawn "${noctalia}" "ipc" "call" "brightness" "decrease"; }

            Print { screenshot; }
            Alt+Print { screenshot-window; }
            Ctrl+Print { screenshot-screen; }

            Mod+Shift+Q repeat=false { close-window; }
            Mod+V { toggle-window-floating; }
            Mod+Shift+V { switch-focus-between-floating-and-tiling; }
            Mod+M { maximize-column; }
            Mod+Shift+F { fullscreen-window; }

            Mod+Left { focus-column-left; }
            Mod+Down { focus-window-down; }
            Mod+Up { focus-window-up; }
            Mod+Right { focus-column-right; }
            Mod+H { focus-column-left; }
            Mod+J { focus-window-down; }
            Mod+K { focus-window-up; }
            Mod+L { focus-column-right; }

            Mod+Ctrl+Left { move-column-left; }
            Mod+Ctrl+Down { move-window-down; }
            Mod+Ctrl+Up { move-window-up; }
            Mod+Ctrl+Right { move-column-right; }
            Mod+Ctrl+H { move-column-left; }
            Mod+Ctrl+J { move-window-down; }
            Mod+Ctrl+K { move-window-up; }
            Mod+Ctrl+L { move-column-right; }

            Mod+Shift+Left { focus-monitor-left; }
            Mod+Shift+Down { focus-monitor-down; }
            Mod+Shift+Up { focus-monitor-up; }
            Mod+Shift+Right { focus-monitor-right; }
            Mod+Shift+H { focus-monitor-left; }
            Mod+Shift+J { focus-monitor-down; }
            Mod+Shift+K { focus-monitor-up; }
            Mod+Shift+L { focus-monitor-right; }

            Mod+Ctrl+Shift+Left { move-column-to-monitor-left; }
            Mod+Ctrl+Shift+Down { move-column-to-monitor-down; }
            Mod+Ctrl+Shift+Up { move-column-to-monitor-up; }
            Mod+Ctrl+Shift+Right { move-column-to-monitor-right; }
            Mod+Ctrl+Shift+H { move-column-to-monitor-left; }
            Mod+Ctrl+Shift+J { move-column-to-monitor-down; }
            Mod+Ctrl+Shift+K { move-column-to-monitor-up; }
            Mod+Ctrl+Shift+L { move-column-to-monitor-right; }

            Mod+Alt+H hotkey-overlay-title="Move Workspaces 1-5 to Left Monitor" { spawn "${lib.getExe move-workspace-group}" "left" "1" "2" "3" "4" "5"; }
            Mod+Alt+L hotkey-overlay-title="Move Workspaces 1-5 to Right Monitor" { spawn "${lib.getExe move-workspace-group}" "right" "1" "2" "3" "4" "5"; }
            Mod+Alt+Shift+H hotkey-overlay-title="Move Workspaces 6-10 to Left Monitor" { spawn "${lib.getExe move-workspace-group}" "left" "6" "7" "8" "9" "10"; }
            Mod+Alt+Shift+L hotkey-overlay-title="Move Workspaces 6-10 to Right Monitor" { spawn "${lib.getExe move-workspace-group}" "right" "6" "7" "8" "9" "10"; }

            Mod+U { focus-workspace-down; }
            Mod+I { focus-workspace-up; }
            Mod+Ctrl+U { move-column-to-workspace-down; }
            Mod+Ctrl+I { move-column-to-workspace-up; }
            Mod+Shift+U { move-workspace-down; }
            Mod+Shift+I { move-workspace-up; }

            Mod+O { consume-or-expel-window-left; }
            Mod+P { consume-or-expel-window-right; }
            Mod+BracketLeft { consume-or-expel-window-left; }
            Mod+BracketRight { consume-or-expel-window-right; }

            Mod+R { switch-preset-column-width; }
            Mod+Shift+R { switch-preset-column-width-back; }
            Mod+C { center-column; }
            Mod+Minus { set-column-width "-10%"; }
            Mod+Equal { set-column-width "+10%"; }
            Mod+Shift+Minus { set-window-height "-10%"; }
            Mod+Shift+Equal { set-window-height "+10%"; }
            Mod+Ctrl+Shift+R { switch-preset-window-height; }
            Mod+Ctrl+R { reset-window-height; }

            Mod+Shift+E hotkey-overlay-title="Session Menu" { spawn "${noctalia}" "ipc" "call" "sessionMenu" "toggle"; }
        }
      '';
    };
  in
    lib.optionalAttrs isX86Linux {
      packages.noctalia-shell = noctalia-shell;
      packages.niri = niri;
    };
}
