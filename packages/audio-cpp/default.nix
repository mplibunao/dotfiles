{
  lib,
  stdenvNoCC,
  fetchurl,
  python3,
}:

# audio.cpp's macOS library, which runs audio models on the GPU, with the eSpeak
# data that it turns text into phonemes with. nixpkgs has no package for it. The
# release is T3 Code's build, which links eSpeak into the library.
#
# modules/ccctl-speech/kokoro-tts-worker.py declares the library's functions by
# hand. Compare its declarations with include/audiocpp.h in the new release
# before changing the version, because a wrong one corrupts memory instead of
# failing.
let
  version = "2026.12.19-signed";
  releaseUrl = "https://github.com/pingdotgg/audio.cpp/releases/download/t3-${version}";

  espeakData = fetchurl {
    url = "${releaseUrl}/audio-t3-${version}-espeak-ng-data.bin";
    hash = "sha256-jO/uYphV1BWBtwnmYKiGkqqYlAPbyLlPtqbZrh1dr6g=";
  };
in
stdenvNoCC.mkDerivation {
  pname = "audio-cpp";
  inherit version;

  src = fetchurl {
    url = "${releaseUrl}/audio-t3-${version}-lib-macos-arm64-metal.tar.gz";
    hash = "sha256-N9muh8Z/NsSVPRzWGtnA11ue8sl4wlowMD+4KokcQqA=";
  };

  # The archive has no top-level folder.
  sourceRoot = ".";

  nativeBuildInputs = [ python3 ];

  dontBuild = true;
  # Keep the library byte-for-byte intact. Stripping it would invalidate its
  # code signature.
  dontFixup = true;

  # The library accepts the packed data file too, but then unpacks it into
  # ~/.cache at run time.
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib"
    cp -R libs/. "$out/lib/"
    python3 -I ${./unpack-espeak-data.py} ${espeakData} "$out/share/espeak-ng-data"
    runHook postInstall
  '';

  meta = {
    description = "C++ inference library for speech and other audio models";
    homepage = "https://github.com/pingdotgg/audio.cpp";
    changelog = "https://github.com/pingdotgg/audio.cpp/releases/tag/t3-${version}";
    # audio.cpp is Apache 2.0, and the eSpeak code and data in it are GPL 3.
    license = [
      lib.licenses.asl20
      lib.licenses.gpl3Plus
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "aarch64-darwin" ];
  };
}
