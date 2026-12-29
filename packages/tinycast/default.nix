{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "tinycast";
  # Stay on 0.22.0 until native TinyCast extensions ship, which upstream
  # expects in early 2027. 0.22.0 is the last release that runs Raycast
  # extensions, and the Bitbucket, GitHub, Jira and other extensions in use
  # here are Raycast extensions. 0.23.0 can't run them. On first launch it
  # offers to remove them or to reinstall 0.22.0 over itself, which fails on
  # the read-only copy Nix installs.
  version = "0.22.0";

  src = fetchurl {
    url = "https://github.com/abue-ammar/tinycast/releases/download/v${finalAttrs.version}/Tinycast-${finalAttrs.version}.zip";
    hash = "sha256-wSPxvh+8silIKZv7J/GPSEBGyBRqzdzlunC2BRitHsY=";
  };

  nativeBuildInputs = [ unzip ];
  dontUnpack = true;

  # Preserve the upstream app's code signature when copying its native binary.
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications"
    unzip -q "$src" -d "$out/Applications"
    test -x "$out/Applications/Tinycast.app/Contents/MacOS/Tinycast"
    runHook postInstall
  '';

  meta = {
    description = "Native macOS launcher with Raycast extension support";
    homepage = "https://github.com/abue-ammar/tinycast";
    changelog = "https://github.com/abue-ammar/tinycast/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "aarch64-darwin" ];
  };
})
