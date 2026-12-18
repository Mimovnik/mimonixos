{
  networking.hostId = "8b2f4d91";

  boot = {
    supportedFilesystems = ["zfs"];

    zfs = {
      forceImportRoot = true;
      devNodes = "/dev/disk/by-id";
    };
  };
}
