# Mainline Linux for the Sony PS3, configured from the in-tree
# `ps3_defconfig` plus the handful of options NixOS/systemd need.
#
# We deliberately do NOT use nixpkgs' common-config.nix (enableCommonConfig
# = false): it enables thousands of drivers that make no sense on a PS3,
# and the PS3 has 256 MiB of RAM, so a lean, mostly built-in kernel is
# what we want. Everything needed to reach the root filesystem (USB host
# controllers, usb-storage, the PS3 internal disk, ext4) is built in, so
# the initrd needs no kernel modules at all.
{
  lib,
  stdenv,
  buildLinux,
  src,
  version,
  ...
}@args:

(buildLinux (
  # Pass through what linuxPackagesFor / .override add (features, ...).
  removeAttrs args [
    "lib"
    "stdenv"
    "buildLinux"
  ]
  // {
    inherit src version;
    modDirVersion = version;

    defconfig = "ps3_defconfig";
    enableCommonConfig = false;
    autoModules = false;
    preferBuiltin = false;
    # Fail the build if any option below doesn't end up in the final
    # .config with the value we asked for: better than silently booting a
    # kernel that is missing something systemd needs.
    ignoreConfigErrors = false;

    # petitboot kexecs a plain ELF vmlinux.
    target = "vmlinux";

    structuredExtraConfig = with lib.kernel; {
      # --- ABI -------------------------------------------------------------
      # Since 6.5 a big-endian ppc64 kernel defaults to the ELFv2 ABI.
      # ELFv1 is what the PS3 platform code has been tested with for
      # 15+ years, and it matches our ELFv1 userspace toolchain.
      PPC64_BIG_ENDIAN_ELF_ABI_V2 = no;

      # --- ps3_defconfig ships a debug kernel; the Cell PPU is slow enough ---
      PROVE_LOCKING = no;
      DEBUG_LOCKDEP = no;
      DEBUG_LIST = no;
      DEBUG_MEMORY_INIT = no;
      DEBUG_INFO_NONE = yes;
      DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT = option no;
      PM_DEBUG = no;
      UEVENT_HELPER = no;

      # --- Things NixOS / systemd require ----------------------------------
      DEVTMPFS = yes;
      DEVTMPFS_MOUNT = yes;
      CGROUPS = yes;
      MEMCG = yes;
      CGROUP_PIDS = yes;
      CGROUP_BPF = yes;
      BPF_SYSCALL = yes;
      INOTIFY_USER = yes;
      SIGNALFD = yes;
      TIMERFD = yes;
      EPOLL = yes;
      FHANDLE = yes;
      CRYPTO_USER_API_HASH = yes;
      CRYPTO_HMAC = yes;
      CRYPTO_SHA256 = yes;
      AUTOFS_FS = yes;
      TMPFS_POSIX_ACL = yes;
      TMPFS_XATTR = yes;
      # The Nix sandbox (and systemd hardening) need seccomp; ps3_defconfig
      # turns it off.
      SECCOMP = yes;
      SECCOMP_FILTER = yes;
      NAMESPACES = yes;
      USER_NS = yes;
      PID_NS = yes;
      NET_NS = yes;
      UTS_NS = yes;
      IPC_NS = yes;
      IKCONFIG = yes;
      IKCONFIG_PROC = yes;

      # NixOS initrd (zstd by default)
      BLK_DEV_INITRD = yes;
      RD_ZSTD = yes;
      RD_GZIP = yes;

      # --- Storage: everything needed to find / is built in ---------------
      USB = yes;
      USB_EHCI_HCD = yes;
      USB_OHCI_HCD = yes;
      USB_STORAGE = yes;
      # Asked before USB itself, so it can only be a module here.
      USB_HID = module;
      PS3_DISK = yes;
      EXT4_FS = yes;
      EXT4_FS_POSIX_ACL = yes;
      # /boot is plain ext2 so every petitboot build can read it; let the
      # ext4 driver mount it instead of the deprecated ext2 driver.
      EXT2_FS = no;
      EXT4_USE_FOR_EXT2 = yes;
      NLS_UTF8 = module;

      # --- Memory: 256 MiB XDR + 256 MiB GDDR3 -----------------------------
      # zram swap, plus the PS3's video RAM as a swap device (ps3vram).
      ZRAM = module;
      # ZRAM_BACKEND_ZSTD = yes;
      # ZRAM_BACKEND_LZ4 = yes;
      # ZRAM_DEF_COMP_ZSTD = yes;
      PS3_VRAM = module;
      SWAP = yes;

      # --- Networking: nftables for the NixOS firewall --------------------
      NETFILTER = yes;
      NETFILTER_ADVANCED = yes;
      NF_CONNTRACK = module;
      NF_TABLES = module;
      NF_TABLES_INET = yes;
      NF_TABLES_IPV4 = yes;
      NF_TABLES_IPV6 = yes;
      NFT_CT = module;
      NFT_LOG = module;
      NFT_LIMIT = module;
      NFT_REJECT = module;
      NFT_REJECT_INET = module;
      NFT_FIB_INET = module;
      NFT_FIB_IPV4 = module;
      NFT_FIB_IPV6 = module;
      NF_LOG_SYSLOG = module;

      # --- Input: DualShock 3 / Sixaxis over USB --------------------------
      NEW_LEDS = yes;
      LEDS_CLASS = yes;
      HID_SONY = module;
    };

    extraMeta = {
      platforms = [ "powerpc64-linux" ];
      description = "Linux ${version} for the Sony PlayStation 3";
    };
  }
)).overrideAttrs (old: {
  postInstall = (old.postInstall or "") + ''
    ${stdenv.cc.bintools.targetPrefix}strip -s -R .comment "$out/vmlinux" -o "$out/vmlinux.strip"
    gzip -n -9 "$out/vmlinux.strip"
    cp -f "$out/vmlinux.strip.gz" "$out/vmlinux"
  '';
})
