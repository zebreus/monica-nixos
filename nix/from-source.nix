# Monica built from its source, which nixpkgs prefers to releases. It has the
# same files as ./package.nix, which the module uses by default.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  php84,
  bun,
  zstd,
  writableTmpDirAsHomeHook,
  testers,
}:
let
  # Bun's cache of the frontend's dependencies for all platforms, so that one
  # hash fits all. From nixpkgs' opencode.
  fetchBunDeps =
    {
      pname,
      src,
      version,
      hash,
    }:
    stdenvNoCC.mkDerivation {
      pname = "${pname}-bun-deps";
      inherit version src;

      strictDeps = true;

      impureEnvVars = lib.fetchers.proxyImpureEnvVars;

      nativeBuildInputs = [
        bun
        writableTmpDirAsHomeHook
        zstd
      ];

      dontConfigure = true;

      buildPhase = ''
        runHook preBuild

        export BUN_INSTALL_CACHE_DIR=$(mktemp -d)/bun-cache
        bun pm fetch --os='*' --cpu='*' --libc='*'
        find "$BUN_INSTALL_CACHE_DIR" -mindepth 2 -maxdepth 3 -type l -delete
        find "$BUN_INSTALL_CACHE_DIR" -mindepth 1 -maxdepth 2 -type d -empty -delete

        mkdir -p $out
        LC_ALL=C tar \
          --sort=name \
          --mtime="@$SOURCE_DATE_EPOCH" \
          --owner=0 --group=0 --numeric-owner \
          --pax-option=exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime \
          --zstd -cf $out/bun-cache.tar.zst \
          -C "$BUN_INSTALL_CACHE_DIR" .

        runHook postBuild
      '';

      dontInstall = true;
      dontFixup = true;

      outputHash = hash;
      outputHashMode = "recursive";
    };
in
php84.buildComposerProject2 (finalAttrs: {
  pname = "monica";
  version = "6.0.0-preview.3";

  src = fetchFromGitHub {
    owner = "monicahq";
    repo = "monica";
    tag = "v${finalAttrs.version}";
    hash = "sha256-VSrxDkS750DnFa+gUV03gEt9PYEls7PjwoDicQI1Tbo=";
  };

  vendorHash = "sha256-Iq83jRrS5ejKdCCuQ2tsFCFI72qTAf7jN9prJZ0lNaQ=";
  # Composer knows alpha and beta versions, but not previews.
  composerVendor = php84.mkComposerVendor {
    inherit (finalAttrs) pname src vendorHash;
    version = lib.replaceStrings [ "-preview." ] [ "-alpha" ] finalAttrs.version;
  };
  # The configure hook sets it to the version, which composer can't read.
  postConfigure = "export COMPOSER_ROOT_VERSION=${finalAttrs.composerVendor.version}";

  bunDeps = fetchBunDeps {
    inherit (finalAttrs) pname version src;
    hash = "sha256-X1bnDn04VsxGXAON88n9mShA2C8OC9mmwpz3lhxp6JM=";
  };

  nativeBuildInputs = [
    bun
    writableTmpDirAsHomeHook
    zstd
  ];

  # The frontend, and the version that the release has in config/.version.
  postBuild = ''
    export BUN_INSTALL_CACHE_DIR=$(mktemp -d)
    tar --zstd --no-same-owner -xf $bunDeps/bun-cache.tar.zst -C "$BUN_INSTALL_CACHE_DIR"
    bun install --offline --frozen-lockfile --ignore-scripts
    # Tailwind makes the classes that the files name, except in files that git
    # ignores, like vendor in upstream's checkout.
    echo /vendor > .gitignore
    # Its build script, `vp build`, with bun as node, like upstream's Docker
    # images.
    bun --bun node_modules/vite-plus/bin/vp build
    # And what the release leaves out.
    rm -r node_modules .gitignore docs spec specs
    echo v${finalAttrs.version} > config/.version
  '';

  # The layout of ./package.nix.
  postInstall = ''
    chmod -R u+w $out/share
    mv $out/share/php/monica/* $out
    rm -r $out/share $out/storage $out/bootstrap/cache
    ln -s /var/lib/monica_6 $out/storage
    ln -s /run/monica_6 $out/bootstrap/cache
    # What `php artisan storage:link` makes, which can't write here.
    ln -s /var/lib/monica_6/app/public $out/public/storage
  '';

  passthru.tests.nixos = testers.runNixOSTest (import ./test.nix finalAttrs.finalPackage);

  meta = {
    description = "Personal relationship manager";
    homepage = "https://github.com/monicahq/monica";
    changelog = "https://github.com/monicahq/monica/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Plus;
    maintainers = [ lib.maintainers.zebreus ];
    platforms = lib.platforms.all;
  };
})
