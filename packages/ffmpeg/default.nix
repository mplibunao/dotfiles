{
  lib,
  ffmpeg,
}:

# My meeting recordings read a macOS audio device through ffmpeg's avfoundation
# input, and with ffmpeg 9.0.2 they lost sound. That version keeps one audio
# buffer and overwrites it when the next arrives, even if it hasn't been read.
# 9.1 waits until the buffer is read.
#
# Once this flake's nixpkgs has ffmpeg 9.1 or newer, delete this package and
# list nixpkgs' `ffmpeg` in tier1.nix.
(ffmpeg.override {
  version = "9.1";
  hash = "sha256-XK9nk9wqoINbMqjTE6dWm4E5b3wmke4vsqeHshgu6UQ=";
}).overrideAttrs
  (previousAttrs: {
    # The nixpkgs recipe adds this patch to every version from 8 on, and 9.1
    # already contains it.
    patches = lib.filter (patch: patch.name or "" != "openapv-1.1-compat.patch") previousAttrs.patches;

    # 9.1 has no OpenGL option, and its configure script rejects unknown ones.
    configureFlags = lib.remove "--disable-opengl" previousAttrs.configureFlags;
  })
