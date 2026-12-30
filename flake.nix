{
  description = "Minimal NixOS for the Sony PlayStation 3 (Cell, ppc64 big-endian), cross-compiled";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Mainline kernel straight from kernel.org; PS3 support is still
    # in-tree. To bump: change the URL *and* `kernelVersion` below, then
    # `nix flake update kernel-src`. The 6.18.y LTS line is the
    # conservative alternative if a new stable regresses on the PS3:
    #   https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.18.65.tar.xz
    kernel-src = {
      url = "https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.4.tar.xz";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      kernel-src,
    }:
    let
      inherit (nixpkgs) lib;

      kernelVersion = "6.4.0";

      defaultKernel = {
        src = kernel-src;
        kernelVersion = kernelVersion;
      };

      mkPs3Linux =
        kernel: final: prev:
        {
          linux_ps3 = final.callPackage ./pkgs/linux-ps3.nix kernel;
          linuxPackages_ps3 = final.linuxPackagesFor final.linux_ps3;
        };

      mkPs3Module =
        kernel:
        {
          imports = [
            ./modules/ps3.nix
            ./modules/petitboot.nix
            ./modules/disk-image.nix
          ];
          nixpkgs.overlays = [ (mkPs3Linux kernel) ];
        };

      # Machines you can build *from*. Nothing is cached for ppc64 BE, so
      # the whole system (toolchain included) is cross-compiled from source.
      buildSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      mkPs3System =
        {
          buildSystem ? "x86_64-linux",
          modules ? [ ./configuration.nix ],
          kernel ? defaultKernel,
        }:
        lib.nixosSystem {
          modules = [
            (mkPs3Module kernel)
            { nixpkgs.buildPlatform = buildSystem; }
          ]
          ++ modules;
        };
    in
    {
      overlays.default = mkPs3Linux defaultKernel;

      nixosModules.ps3 = mkPs3Module defaultKernel;

      # For `nixos-rebuild switch --flake .#ps3 --target-host root@ps3`.
      nixosConfigurations.ps3 = mkPs3System { };

      lib = { inherit mkPs3Linux mkPs3Module mkPs3System; };

      packages = lib.genAttrs buildSystems (
        buildSystem:
        let
          system = mkPs3System { inherit buildSystem; };
        in
        {
          default = system.config.system.build.ps3Image;
          image = system.config.system.build.ps3Image;
          toplevel = system.config.system.build.toplevel;
          kernel = system.config.boot.kernelPackages.kernel;
        }
      );

      formatter = lib.genAttrs buildSystems (s: nixpkgs.legacyPackages.${s}.nixfmt);
    };
}
