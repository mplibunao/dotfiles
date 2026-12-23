{
  lib,
  fetchurl,
  linkFarm,
}:

# Qwen3-TTS 1.7B CustomVoice in MLX's 8-bit format, at one revision of its
# Hugging Face repository, as a folder that mlx-audio loads by path. It holds
# the files mlx-audio's loader reads (`*.json`, `*.safetensors`, `*.txt`), and
# not the README or .gitattributes. The two weight files make up 2.9 GiB.
#
# Each file is fetched by URL at the pinned revision and checked against its
# hash. The two weight files' hashes are the LFS SHA-256 values that Hugging
# Face publishes for that revision.
let
  repo = "mlx-community/Qwen3-TTS-12Hz-1.7B-CustomVoice-8bit";
  rev = "41d3337e8b7f2843a75841595fc14e4b9a7a4b96";

  files = {
    "config.json" = "sha256-Q/KfmrVc84e9LOHQfp2VpcqJdPov2k4rRcE65kqtO/o=";
    "generation_config.json" = "sha256-8bkLRRPzs0xihRBJ4kkte0xZQNrxJ2+JyCuO8EEn86o=";
    "merges.txt" = "sha256-WZurVAdQiHdLFzP96GXVvXR8vMelR8W8EmEOh04m9eM=";
    "model.safetensors" = "sha256-tpb0v0X1RJe23nWJgedvFBC9aK8FpldHfe5GawIC3xo=";
    "model.safetensors.index.json" = "sha256-JVHtAtwoi5DNa37JhlJDPwjvKumPs+2lJIpLnltH0Is=";
    "preprocessor_config.json" = "sha256-793hAi6p12kov3qc1TE5E49bouRm6Dfwj2EFqxrxwRk=";
    "tokenizer_config.json" = "sha256-3Dwxw72u3VAWOCuzy+BzIwJnda1R9aT7VkUFmSrkpnA=";
    "vocab.json" = "sha256-yhDX6fs+0YV13R4neiV5wW0QjjLydDloSvoOELFECRA=";
    "speech_tokenizer/config.json" = "sha256-7mW7kByHZmSrhwfEhxV6oabuV8ZZabKPteydwhHmgWc=";
    "speech_tokenizer/configuration.json" = "sha256-a8JtZOtQJLTR2rWlI3GVi0KSVtbJ1ZeH8fUpSlTgzr0=";
    "speech_tokenizer/model.safetensors" = "sha256-g2t7NX9epD6ImTajcJr2jf43UYgazv5Ozw29MLpXElg=";
    "speech_tokenizer/preprocessor_config.json" = "sha256-/LOAXll+eG1AZ3BuYC9miFJGQPjTOWeQ4uCbWUL8vfs=";
  };

  fetchFile =
    path: hash:
    fetchurl {
      name = "qwen3-tts-" + builtins.replaceStrings [ "/" ] [ "-" ] path;
      url = "https://huggingface.co/${repo}/resolve/${rev}/${path}";
      inherit hash;
    };
in
linkFarm "qwen3-tts-12hz-1.7b-customvoice-8bit" (lib.mapAttrs fetchFile files)
