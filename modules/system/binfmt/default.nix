{
  flake.nixosModules.systemBinfmt = {
    programs.appimage = {
      enable = true;
      binfmt = true;
    };

    boot.binfmt = {
      emulatedSystems = ["aarch64-linux"];
      addEmulatedSystemsToNixSandbox = false;
    };
  };
}
