{ config, pkgs, lib, ... }:

let
  cmpProfile = "8gb";
  cmpunlockerSrc = pkgs.fetchFromGitHub {
    owner = "Clancy508";
    repo = "cmpunlocker";
    rev = "2c7e2ecd7944e791fec040d2680036beb4a9327b";
    hash = "sha256-0000000000000000000000000000000000000000=";
  };

  patchedNvidiaPackage = config.boot.kernelPackages.nvidiaPackages.mkDriver {
    version = "615.78.08";
    sha256_64bit = "sha256-Pj9t3cLudnoIGFMAr3vjyyhuznZpjS3eNSRZl4LQf/4=";
    openSha256 = "sha256-rQHOOOY4KL92Ww3KDwh+j4eGU7oNAH8LutZC5wmFnPo=";
    persistencedSha256 = "sha256-aXmD2VY1RLlgAnlHhOUMWzvMyhI6JTClcFLm4imF/mA=";
    settingsSha256 = "sha256-000000000000000000000000000000000000=";
  };
in
{
  hardware.nvidia = {
    nvidiaPersistenced = true;
    open = true;
    nvidiaSettings = false; # Disable the GUI configurator
  };

}
