{
  lib,
  stdenvNoCC,
  fetchurl,
  installShellFiles,
  writeShellApplication,
  curl,
  git,
  jq,
}: let
  pin = builtins.fromJSON (builtins.readFile ./pin.json);
  repo = "https://github.com/incident-io/inc";
  targets = {
    aarch64-darwin = "darwin_arm64";
    aarch64-linux = "linux_arm64";
    x86_64-darwin = "darwin_amd64";
    x86_64-linux = "linux_amd64";
  };
  target = targets.${stdenvNoCC.hostPlatform.system};
in
  stdenvNoCC.mkDerivation {
    pname = "inc";
    inherit (pin) version;

    src = fetchurl {
      url = "${repo}/releases/download/v${pin.version}/inc_${pin.version}_${target}.tar.gz";
      sha256 = pin.hashes.${target};
    };

    sourceRoot = ".";
    nativeBuildInputs = [installShellFiles];
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 inc "$out/bin/inc"
      installShellCompletion --cmd inc \
        --bash completions/inc.bash --zsh completions/inc.zsh --fish completions/inc.fish
      runHook postInstall
    '';

    passthru.updateScript = writeShellApplication {
      name = "update-inc";
      runtimeInputs = [curl git jq];
      text = ''
        cd "$(git rev-parse --show-toplevel)"
        pin=pkgs/inc/pin.json
        tmp=$(mktemp "$pin.XXXXXX")
        trap 'rm -f "$tmp"' EXIT

        curl -fsSL https://api.github.com/repos/incident-io/inc/releases/latest |
          jq -e --argjson targets '${builtins.toJSON (builtins.attrValues targets)}' '
            INDEX(.assets[]; .name) as $assets
            | (.tag_name | ltrimstr("v")) as $version
            | reduce $targets[] as $target ({version: $version, hashes: {}};
                "inc_\($version)_\($target).tar.gz" as $file
                | .hashes[$target] = (
                    ($assets[$file].digest // "" | capture("^sha256:(?<hex>[0-9a-f]{64})$").hex)
                    // error("Missing SHA-256 for \($file)")
                  )
              )
          ' > "$tmp"
        chmod 644 "$tmp"
        mv "$tmp" "$pin"
      '';
    };

    meta = {
      description = "Command-line interface for incident.io";
      homepage = repo;
      license = lib.licenses.mit;
      mainProgram = "inc";
      platforms = builtins.attrNames targets;
    };
  }
