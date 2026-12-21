{
  stdenv,
  swift,
}:

# Swift programs on macOS load the Swift runtime from /usr/lib/swift, so the
# compiler is a build input only and stays out of the installed closure.
stdenv.mkDerivation {
  pname = "monitor";
  version = "0.1.0";

  src = ./.;

  nativeBuildInputs = [ swift ];

  # swiftc ignores MACOSX_DEPLOYMENT_TARGET and otherwise sets the binary's
  # minimum macOS version to the version of the Mac that builds it. Passing
  # the target keeps that minimum at the value the Nix build environment sets.
  buildPhase = ''
    runHook preBuild
    swiftc -O -target "arm64-apple-macosx$MACOSX_DEPLOYMENT_TARGET" *.swift -o monitor
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 monitor "$out/bin/monitor"
    runHook postInstall
  '';

  meta = {
    description = "Switch the AOC U27G4XM between display modes by changing HDR and the refresh mode";
    mainProgram = "monitor";
    platforms = [ "aarch64-darwin" ];
  };
}
