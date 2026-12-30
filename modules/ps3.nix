# Hardware support and sane defaults for NixOS on a Sony PlayStation 3
# (Cell Broadband Engine: one 3.2 GHz PPU, 2 threads, 256 MiB XDR RAM)
# running under the LV1 hypervisor via OtherOS / petitboot.
{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:

let
  cfg = config.hardware.ps3;
in
{
  imports = [ "${modulesPath}/profiles/minimal.nix" ];

  options.hardware.ps3 = {
    vramSwap.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Use the PS3's 256 MiB of (otherwise idle) GDDR3 video RAM as swap,
        through the ps3vram block driver.
      '';
    };
  };

  config = {
    # Big-endian ppc64, glibc, ELFv1 ABI. Not powerpc64le, and not ELFv2:
    # glibc doesn't support ELFv2 on big-endian.
    nixpkgs.hostPlatform = lib.mkDefault lib.systems.examples.ppc64-elfv1 // {
      gcc = {
        cpu = "cell";
        tune = "cell";
      };
    };

    boot.kernelPackages = pkgs.linuxPackages_ps3;

    # Everything needed to reach / is built into the kernel.
    boot.initrd.includeDefaultModules = false;
    # ...except a USB keyboard for the emergency shell.
    boot.initrd.availableKernelModules = lib.mkForce [
      "usbhid"
      "hid_generic"
    ];
    boot.initrd.allowMissingModules = true;
    hardware.enableRedistributableFirmware = false;

    boot.kernelParams = [ "console=tty0" ];
    boot.consoleLogLevel = lib.mkDefault 4;

    boot.loader.grub.enable = false;
    boot.loader.petitboot.enable = lib.mkDefault true;

    # --- Memory --------------------------------------------------------
    zramSwap = {
      enable = lib.mkDefault true;
      algorithm = "zstd";
      memoryPercent = 75;
      priority = 100;
    };

    boot.kernelModules = lib.mkIf cfg.vramSwap.enable [ "ps3vram" ];
    systemd.services.ps3vram-swap = lib.mkIf cfg.vramSwap.enable {
      description = "Swap on PS3 video RAM";
      wantedBy = [ "dev-ps3vram.device" ];
      bindsTo = [ "dev-ps3vram.device" ];
      after = [ "dev-ps3vram.device" ];
      before = [ "swap.target" ];
      unitConfig.DefaultDependencies = false;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      path = [ pkgs.util-linux ];
      script = ''
        mkswap /dev/ps3vram
        swapon -p 10 /dev/ps3vram
      '';
      preStop = "swapoff /dev/ps3vram";
    };

    # --- Keep the system small ------------------------------------------
    fonts.fontconfig.enable = lib.mkDefault false;
    system.disableInstallerTools = lib.mkDefault true;
    services.journald.settings.Journal.SystemMaxUse = lib.mkDefault "32M";
    boot.enableContainers = lib.mkDefault false;
    services.lvm.enable = lib.mkDefault false;
    # Otherwise pulls xauth and half of libX11 into PAM.
    security.pam.services.su.forwardXAuth = lib.mkForce false;

    # --- Help the system through the initial boot sequence on a slow drive ---
    systemd.settings.Manager = {
      DefaultTimeoutStartSec = "600s";
      RuntimeWatchdogSec = "off";
    };

    # The Nix daemon on the PS3 is only there to receive closures built
    # elsewhere (nixos-rebuild --target-host). Don't let it try to build.
    nix.settings = {
      max-jobs = lib.mkDefault 0;
      experimental-features = [
        "nix-command"
        "flakes"
      ];
    };

    networking.nftables.enable = lib.mkDefault true;
  };
}
