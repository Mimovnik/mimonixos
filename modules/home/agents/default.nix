{
  getSystem,
  inputs,
  ...
}: {
  flake.homeModules.homeAgents = {pkgs, ...}: let
    systemConfig = getSystem pkgs.stdenv.hostPlatform.system;
  in {
    home.file = {
      ".codex/AGENTS.md".source = ./human-in-the-loop-mode.md;
      ".agents/skills/review-risks" = {
        source = ./skills/review-risks;
      };
      ".agents/skills/review-quality" = {
        source = ./skills/review-quality;
      };
      ".agents/skills/handle-review-comments" = {
        source = ./skills/handle-review-comments;
      };
      ".agents/skills/load-review".source = ./skills/load-review;
      ".agents/skills/landscape" = {
        source = ./skills/landscape;
      };

      ".claude/CLAUDE.md".source = ./human-in-the-loop-mode.md;
      ".claude/skills/review-risks".source = ./skills/review-risks;
      ".claude/skills/review-quality".source = ./skills/review-quality;
      ".claude/skills/handle-review-comments".source = ./skills/handle-review-comments;
      ".claude/skills/load-review".source = ./skills/load-review;
      ".claude/skills/landscape".source = ./skills/landscape;
    };

    home.packages = [
      systemConfig.packages.codex
      pkgs.bubblewrap
      pkgs.mcp-nixos
      pkgs.claude-code
    ];
  };

  perSystem = {pkgs, ...}: {
    packages.codex = inputs.nix-wrapper-modules.lib.wrapPackage {
      inherit pkgs;
      package = pkgs.codex;
      addFlag = [
        ["-c" "tui.show_tooltips=false"]
        ["-c" ''mcp_servers.nixos.command="${pkgs.mcp-nixos}/bin/mcp-nixos"'']
        ["-c" ''mcp_servers.linear.url="https://mcp.linear.app/mcp"'']
      ];
    };
  };
}
