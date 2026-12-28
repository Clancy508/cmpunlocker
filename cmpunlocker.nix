{ config, pkgs, ... }:

let
  cmpunlockerSrc = pkgs.fetchFromGitHub {
    owner = "Clancy508";
    repo = "cmpunlocker";
    rev = "93fa8581bfce835f68f6151f7e8981bed617c02a";
    hash = "sha256-ALT68O4LxYpueSDvmG9tS9rqB3i1qjtL1KF3XlUfkPE=";
  };

  cmpunlockerPatches = map (name: "${cmpunlockerSrc}/driver/patches/${name}") [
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

  patchedNvidiaPackage = config.boot.kernelPackages.nvidiaPackages.mkDriver {
    version = "615.78.08";
    sha256_64bit = "sha256-Pj9t3cLudnoIGFMAr3vjyyhuznZpjS3eNSRZl4LQf/4=";
    openSha256 = "sha256-HBINiOjL0ZJLIAJeNIBYHBnwgUXtNwPPtnFpAI1YwF4=";
    persistencedSha256 = "sha256-RzeR6Ldct6MUxjnXRyThdh5Y3jjMehTVg85MtwuWNX4=";
    settingsSha256 = "sha256-inDRpG02sdDgHmlqgu/DsgK8OFdOt1fZIYyXdhlGC/c=";
    patches = cmpunlockerPatches;
  };
in
{
  hardware.nvidia = {
    package = patchedNvidiaPackage;
    nvidiaPersistenced = true;
    open = true;
    nvidiaSettings = false;
  };
}
