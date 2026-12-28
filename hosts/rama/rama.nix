{
  inputs,
  self,
  withSystem,
  ...
}: let
  hostname = "rama";
  system = "x86_64-linux";
  username = "mimovnik";
in {
  flake.nixosConfigurations.${hostname} = inputs.nixpkgs.lib.nixosSystem {
    specialArgs = {
      inherit system hostname username;
    };

    modules = [
      self.nixosModules.systemLinuxBase
      self.nixosModules.systemBoot
      self.nixosModules.systemDesktopNiri
      self.nixosModules.systemCommonHostnames
      self.nixosModules.systemSteam
      self.nixosModules.systemBinfmt
      self.nixosModules.systemCommonMouseAccel

      inputs.nixos-hardware.nixosModules.framework-intel-core-ultra-series3

      ./_hardware-configuration.nix
      ./_disko-config.nix
      ./_zfs.nix

      inputs.disko.nixosModules.disko

      {
        hardware.enableRedistributableFirmware = true;
        networking.networkmanager.wifi.powersave = false;
        services.tlp.settings = {
          TLP_PROFILE_BAT = "SAV";
          WIFI_PWR_ON_BAT = "off";
        };
        services.upower.enable = true;
        security.pam.services.sudo.fprintAuth = false;

        defaults.niri = {
          enable = true;

          workspaces = {
            "1".output = "eDP-1";
            "2".output = "eDP-1";
            "3".output = "eDP-1";
            "4".output = "eDP-1";
            "5".output = "eDP-1";
          };

          extraConfig = ''
            output "eDP-1" {
                mode "2880x1920@60"
                scale 1.875
                variable-refresh-rate on-demand=true
            }

            window-rule {
                match app-id=r#"^steam_app_[0-9]+$"#
                match app-id=r#"(?i)^factorio$"#
                match title=r#"^Factorio$"#
                variable-refresh-rate true
            }
          '';

          kanshi.profiles.rama = {
            config = ''
              output "eDP-1" {
                  enable
                  mode 2880x1920@60Hz
                  position 0,0
                  scale 1.875
              }
            '';
          };
        };
      }
    ];
  };

  flake.homeConfigurations."${username}@${hostname}" = inputs.home-manager.lib.homeManagerConfiguration {
    pkgs = withSystem system ({pkgs, ...}: pkgs);

    extraSpecialArgs = {
      inherit system hostname username;
    };

    modules = [
      inputs.nixvim.homeModules.nixvim
      inputs.nix-index-database.homeModules.default

      self.homeModules.homeBase
      self.homeModules.homeShell
      self.homeModules.homeNixvim
      self.homeModules.homePrograms
      self.homeModules.homeAgents
      self.homeModules.homeDesktopApps
    ];
  };
}
