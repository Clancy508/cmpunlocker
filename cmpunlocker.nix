{ config, lib, pkgs, ... }:

let
  cmpProfile = config.hardware.cmpunlocker.memoryProfile;
  gen2Enabled = config.hardware.cmpunlocker.pcieGen2.enable;

  cmpunlockerSrc = pkgs.fetchFromGitHub {
    owner = "Clancy508";
    repo = "cmpunlocker";
    rev = "950e7fab06ad254fedffe5ec9db25381fc957fc5";
    hash = "sha256-ALT68O4LxYpueSDvmG9tS9rqB3i1qjtL1KF3XlUfkPE=";
  };

  cmpunlockerPatchNames = [
    "sec2-postbl-plm-ss-cfg.patch"
    "booter-verify.patch"
    "late-pma.patch"
    "bar0-pramin-clamp.patch"
    "ce-scrub-workarounds.patch"
    "persistent-sw-state.patch"
    "pcie-gen2.patch"
    "pcie-gen2-probe-retrain.patch"
    "name-string.patch"
    "bar1-resize-unlock.patch"
    "cmp-sku-mask.patch"
    "ecc-enable.patch"
    "ecc-fbpa-static.patch"
    "ecc-reporting.patch"
  ];

  cmpunlockerPatches = map (name: "${cmpunlockerSrc}/driver/patches/${name}") cmpunlockerPatchNames;

  cmpProfileGeometry = {
    "8gb" = {
      cfg1 = "0x02779000U";
      lmr = "0x0000020BU";
      fbBytes = "0x0000001000000000ULL";
    };
    "10gb" = {
      cfg1 = "0x02669000U";
      lmr = "0x0000028AU";
      fbBytes = "0x0000000A00000000ULL";
    };
  };

  selectedGeometry = if cmpProfile == "auto" then null else cmpProfileGeometry.${cmpProfile};

  cmpProfilePatch =
    if cmpProfile == "auto" then
      [ ]
    else
      [
        (pkgs.writeText "cmpunlocker-${cmpProfile}-profile.patch" ''
          --- a/src/nvidia/src/kernel/gpu/gsp/kernel_gsp.c
          +++ b/src/nvidia/src/kernel/gpu/gsp/kernel_gsp.c
          @@ -5568,19 +5568,8 @@
 
                   {
                       NvU32 devId = pGpu->idInfo.PCIDeviceID >> 16;
          -            NvU32 cfg1Value;
          -            NvU32 lmrValue;
          -
          -            if (devId == SEC2_POSTBL_TIMING_CMP_170HX_8GB_PCI_DEVICE_ID)
          -            {
          -                cfg1Value = 0x02779000U;
          -                lmrValue  = 0x0000020BU;
          -            }
          -            else
          -            {
          -                cfg1Value = 0x02669000U;
          -                lmrValue  = 0x0000028AU;
          -            }
          +            NvU32 cfg1Value = ${selectedGeometry.cfg1};
          +            NvU32 lmrValue  = ${selectedGeometry.lmr};
 
                   GPU_REG_WR32(pGpu, 0x0082381cU, 0x88888888U);
                   GPU_REG_WR32(pGpu, 0x00823820U, 0x00000008U);
          @@ -8082,9 +8071,7 @@
                   {
                       NV2080_CTRL_CMD_FB_GET_FB_REGION_INFO_PARAMS *pFbRegionInfoParams =
                           &pGSCI->fbRegionInfoParams;
          -            NvU64 targetFbBytes = (devId == SEC2_POSTBL_TIMING_CMP_170HX_8GB_PCI_DEVICE_ID)
          -                                    ? 0x0000001000000000ULL
          -                                    : 0x0000000A00000000ULL;
          +            NvU64 targetFbBytes = ${selectedGeometry.fbBytes};
                       NvU32 numRegions = pFbRegionInfoParams->numFBRegions;
 
        '')
      ];

  gen2Hammer = pkgs.runCommand "cmpunlocker-gen2-hammer" {
    nativeBuildInputs = [ pkgs.gnused ];
  } ''
    sed 's|^PATH=.*$|PATH=${lib.makeBinPath [ pkgs.coreutils pkgs.gawk pkgs.pciutils ]}|' \
      ${cmpunlockerSrc}/tools/hammer.sh > "$out"
    chmod +x "$out"
  '';

  baseNvidiaPackage = config.boot.kernelPackages.nvidiaPackages.mkDriver {
    version = "615.78.08";
    sha256_64bit = "sha256-Pj9t3cLudnoIGFMAr3vjyyhuznZpjS3eNSRZl4LQf/4=";
    openSha256 = "sha256-rQHOOOY4KL92Ww3KDwh+j4eGU7oNAH8LutZC5wmFnPo=";
    persistencedSha256 = "sha256-aXmD2VY1RLlgAnlHhOUMWzvMyhI6JTClcFLm4imF/mA=";
    settingsSha256 = "sha256-000000000000000000000000000000000000=";
    patches = cmpunlockerPatches;
    patchesOpen = cmpunlockerPatches ++ cmpProfilePatch;
  };

  patchedNvidiaPackage = baseNvidiaPackage // {
    open = lib.mapNullable (
      openPackage:
      openPackage.overrideAttrs (old: {
        makeFlags = (old.makeFlags or [ ]) ++ [
          "NV_BUILD_USER=nix-builder"
          "NV_BUILD_HOST=nix-builder"
        ];
      })
    ) baseNvidiaPackage.open;
  };
in
{
  options.hardware.cmpunlocker = {
    memoryProfile = lib.mkOption {
      type = lib.types.enum [ "auto" "8gb" "10gb" ];
      default = "auto";
      description = ''
        CMP 170HX memory geometry. "auto" selects the geometry from the GPU's
        PCI device ID; forcing a profile builds it for either supported ID.
      '';
    };

    pcieGen2.enable = lib.mkEnableOption "early-boot CMP 170HX PCIe Gen2 retraining" // {
      default = true;
    };
  };

  config = {
    boot.extraModprobeConfig = lib.mkIf gen2Enabled ''
      options nvidia NVreg_RegistryDwords="RmForceEnableGen2=1;RMPcieLinkSpeed=0x1"
    '';

    systemd.services.cmpunlocker-gen2 = lib.mkIf gen2Enabled {
      description = "CMP 170HX early-boot PCIe Gen2 retrain";
      wantedBy = [ "sysinit.target" ];
      after = [ "sysinit.target" ];
      before = [ "basic.target" "multi-user.target" "graphical.target" ];
      unitConfig = {
        DefaultDependencies = false;
      };
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${pkgs.bash}/bin/bash ${gen2Hammer}";
        TimeoutStartSec = "0";
      };
    };

    hardware.nvidia = {
      package = patchedNvidiaPackage;
      nvidiaPersistenced = true;
      open = true;
      nvidiaSettings = false;
    };
  };
}
