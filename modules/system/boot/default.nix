{
  flake.nixosModules.systemBoot = {
    lib,
    pkgs,
    ...
  }: {
    boot = {
      kernelPackages = lib.mkDefault pkgs.linuxPackages_7_3;

      loader = {
        systemd-boot.enable = true;
        efi.canTouchEfiVariables = true;
      };
      tmp.cleanOnBoot = true;

      # Plymouth boot splash - silent boot configuration
      plymouth = {
        enable = true;
        theme = "breeze";
      };

      # Silent boot - suppress kernel messages and boot text
      consoleLogLevel = 0;
      kernelParams = [
        "quiet"
        "splash"
        "boot.shell_on_fail"
        "loglevel=3"
        "rd.systemd.show_status=false"
        "rd.udev.log_level=3"
        "udev.log_priority=3"
      ];
    };
  };
}
