{
  lib,
  buildPythonPackage,
  fetchFromGitHub,

  # build-system
  setuptools,

  # dependencies
  anyio,
  certifi,
  filelock,
  fsspec,
  huggingface-hub,
  jinja2,
  miniaudio,
  mlx-bin,
  mlx-metal-macos26,
  numpy,
  requests,
  scipy,
  sentencepiece,
  sounddevice,
  tqdm,
  transformers,
  urllib3,
}:

let
  # nixpkgs builds `mlx` from source without its Metal kernels, because the
  # Metal compiler isn't open source, so that build runs on the CPU alone.
  # `mlx-bin` is upstream's wheel with the Metal runtime. Of that runtime's
  # builds in nixpkgs, the one for macOS 26 is the newest, and nixpkgs notes
  # that it adds kernels for newer GPUs on macOS 26.2 or later.
  mlx = mlx-bin.override { mlx-metal = mlx-metal-macos26; };
in
buildPythonPackage (finalAttrs: {
  pname = "mlx-audio";
  version = "0.6.12";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "Blaizzy";
    repo = "mlx-audio";
    tag = "v${finalAttrs.version}";
    hash = "sha256-Ky77vCKL8W0TflzidUScnvt0VHnWyF7hTh9ymw7VP5Q=";
  };

  # The package builds with the setuptools in nixpkgs, which is older than
  # the pyproject's floor.
  postPatch = ''
    substituteInPlace pyproject.toml \
      --replace-fail '"setuptools>=84.1.0"' '"setuptools"'
  '';

  build-system = [ setuptools ];

  # Upstream sets these two as security floors for its HTTP and Hugging Face
  # code, and nixpkgs has the releases just before them. The voice worker
  # loads its model from a store path with the Hugging Face libraries offline,
  # so it opens no connection.
  pythonRelaxDeps = [
    "filelock"
    "urllib3"
  ];

  dependencies = [
    anyio
    certifi
    filelock
    fsspec
    huggingface-hub
    jinja2
    miniaudio
    mlx
    numpy
    requests
    scipy
    sentencepiece
    sounddevice
    tqdm
    transformers
    urllib3
  ];

  pythonImportsCheck = [ "mlx_audio.tts.utils" ];

  meta = {
    description = "Text-to-speech and speech-to-speech inference on Apple's MLX framework";
    homepage = "https://github.com/Blaizzy/mlx-audio";
    changelog = "https://github.com/Blaizzy/mlx-audio/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.mit;
    platforms = [ "aarch64-darwin" ];
  };
})
