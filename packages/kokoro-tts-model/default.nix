{ fetchurl }:

# Kokoro 82M in audio.cpp's 8-bit format, at one revision of its Hugging Face
# repository. The single file holds the weights and all 54 voices. The hash is
# the LFS SHA-256 value that Hugging Face publishes for that revision.
#
# audio.cpp recognizes the format by the `.gguf` at the end of the store path.
let
  repo = "audio-cpp/audio.cpp-gguf";
  rev = "dac3915042a8ddfbb79f87b108214fda57e4b753";
  file = "kokoro-82m-q8_0.gguf";
in
fetchurl {
  name = file;
  url = "https://huggingface.co/${repo}/resolve/${rev}/Kokoro-82M-GGUF/${file}";
  hash = "sha256-mkymF2RgzcjHhFuATAu+haR5HuP//1aKP9rbtwjGP0c=";
}
