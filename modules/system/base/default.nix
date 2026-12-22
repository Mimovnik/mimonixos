{
  withSystem,
  self,
  inputs,
  ...
}: {
  # Shared by every NixOS config, WSL and bare-metal Linux alike.
  # Bare-metal/desktop-only bits live in systemLinuxBase; WSL-only bits
  # live in the host (hosts/zibuk/zibuk.nix).
  flake.nixosModules.systemBase = {
    pkgs,
    system,
    hostname,
    username,
    ...
  }: {
    imports = [
      inputs.nixpkgs.nixosModules.readOnlyPkgs

      self.nixosModules.systemCommonAuthorizedKeys
      self.nixosModules.systemCommonTailscale
    ];

    # Use the same nixpkgs as perSystem
    # https://flake.parts/system.html
    nixpkgs.pkgs = withSystem system (
      {pkgs, ...}: pkgs
    );

    boot.kernel.sysctl."vm.swappiness" = 0;

    # Services
    services.openssh = {
      enable = true;
      settings.PasswordAuthentication = false;
    };

    # Shell
    programs = {
      zsh.enable = true;

      nh = {
        enable = true;
        package = pkgs.nh;
        clean = {
          enable = true;
          dates = "weekly";
          extraArgs = "--keep 3 --keep-since 14d --keep-one";
        };
        flake = "/home/${username}/.mimonixos";
      };

      # https://github.com/nix-community/nix-ld
      nix-ld.enable = true;
    };
    users.defaultUserShell = pkgs.zsh;

    # Variables
    environment.variables.EDITOR = "vim";

    # Networking
    networking = {
      hostName = hostname;
      # Open ports in the firewall.
      # firewall.allowedTCPPorts = [ ... ];
      # firewall.allowedUDPPorts = [ ... ];
      firewall.enable = true;
    };

    # Users
    ## Don't forget to set a password with ‘passwd’.
    users.users.${username} = {
      isNormalUser = true;
      description = username;
      extraGroups = ["networkmanager" "wheel" "dialout" "video"];
      initialHashedPassword = "$y$j9T$LbWJ5akVYZD726dlgAc0c1$cbVuR3O5.Hc7y5r49xIIMzK.T/1evgK0h3Zy719RBgD";
    };

    # Nix
    nix = {
      package = pkgs.lixPackageSets.latest.lix;

      settings = {
        experimental-features = [
          "nix-command"
          "flakes"
          "auto-allocate-uids"
          "cgroups"
        ];

        max-jobs = "auto";

        auto-allocate-uids = true;
        use-cgroups = true;
        extra-system-features = ["uid-range"];

        # Make legacy nix commands use the XDG base directories instead of creating directories in $HOME.
        use-xdg-base-directories = true;

        # The maximum number of parallel TCP connections used to fetch files from binary caches and by other downloads.
        # It defaults to 25. 0 means no limit.
        http-connections = 128;

        # This option defines the maximum number of substitution jobs that Nix will try to run in
        # parallel. The default is 16. The minimum value one can choose is 1 and lower values will be
        # interpreted as 1.
        max-substitution-jobs = 128;

        # The number of lines of the tail of the log to show if a build fails.
        log-lines = 25;

        # When free disk space in /nix/store drops below min-free during a build, Nix performs a
        # garbage-collection until max-free bytes are available or there is no more garbage.
        # A value of 0 (the default) disables this feature.
        min-free = 20 * 1024 * 1024 * 1024; # 20 GiB
        max-free = 40 * 1024 * 1024 * 1024; # 40 GiB

        # Prevent garbage collection from altering nix-shells managed by nix-direnv
        # https://github.com/nix-community/nix-direnv#installation
        keep-outputs = true;
        keep-derivations = true;

        # Automatically detect files in the store that have identical contents, and replaces
        # them with hard links to a single copy. This saves disk space.
        auto-optimise-store = true;

        # Whether to warn about dirty Git/Mercurial trees.
        warn-dirty = false;

        ################
        # Substituters #
        ################

        # The timeout (in seconds) for establishing connections in the binary cache substituter.
        # It corresponds to curl’s –connect-timeout option. A value of 0 means no limit.
        connect-timeout = 5;

        trusted-users = [
          "mimovnik"
        ];

        builders-use-substitutes = true;
        always-allow-substitutes = true;

        # If set to true, Nix will fall back to building from source if a binary substitute
        # fails. This is equivalent to the –fallback flag. The default is false.
        fallback = false;

        substituters = [
          "https://cache.nixos.org"
          "https://cache.dartkit.pl/dartkitos"
          "https://nixos-raspberrypi.cachix.org"
        ];

        trusted-substituters = [
          "https://cache.nixos.org"
          "https://cache.dartkit.pl/dartkitos"
          "https://nixos-raspberrypi.cachix.org"
        ];

        trusted-public-keys = [
          "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          "dartkitos:qbEVIC7PCAV2tfg+nUbUT9LqK30r6sdh9vOOcoiag40="
          "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
        ];
      };
    };

    # Required by Lix cgroups/uid-range support.
    # https://docs.lix.systems/manual/lix/stable/release-notes/rl-2.94.html#new-cgroup-delegation-model
    systemd.services.nix-daemon.serviceConfig = {
      Delegate = true;
      DelegateSubtree = "supervisor";
    };

    # System-wide packages
    environment.systemPackages = with pkgs; [
      vim
      git
      nix-prefetch-git
      just
      ripgrep
      nix-tree
      home-manager
      alejandra
      nixd
      usbutils
      jq
    ];

    # Locale
    time.timeZone = "Europe/Warsaw";
    i18n.defaultLocale = "en_US.UTF-8";
    i18n.extraLocaleSettings = {
      LC_ADDRESS = "pl_PL.UTF-8";
      LC_IDENTIFICATION = "pl_PL.UTF-8";
      LC_MEASUREMENT = "pl_PL.UTF-8";
      LC_MONETARY = "pl_PL.UTF-8";
      LC_NAME = "pl_PL.UTF-8";
      LC_NUMERIC = "pl_PL.UTF-8";
      LC_PAPER = "pl_PL.UTF-8";
      LC_TELEPHONE = "pl_PL.UTF-8";
      LC_TIME = "pl_PL.UTF-8";
    };

    # This value determines the NixOS release from which the default
    # settings for stateful data, like file locations and database versions
    # on your system were taken. It‘s perfectly fine and recommended to leave
    # this value at the release version of the first install of this system.
    # Before changing this value read the documentation for this option
    # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
    system.stateVersion = "25.05"; # Did you read the comment?
  };
}
