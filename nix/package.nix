# Monica's release, which comes with its PHP dependencies and its built
# frontend. ./from-source.nix builds the same files. The store is read-only, so
# the folders that Monica writes to are links: storage to the state in
# /var/lib/monica_6, and Laravel's caches to /run/monica_6. ./module.nix makes
# both.
{
  lib,
  stdenvNoCC,
  fetchurl,
  testers,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "monica";
  version = "6.0.0-preview.3";

  src = fetchurl {
    url = "https://github.com/monicahq/monica/releases/download/v${finalAttrs.version}/monica-v${finalAttrs.version}.tar.bz2";
    hash = "sha256-rCB8/43hibNnAIPTAUuWB273Oeh1FHThqprP1CyvAUQ=";
  };

  installPhase = ''
    runHook preInstall
    cp -r . $out
    rm -r $out/storage $out/bootstrap/cache
    ln -s /var/lib/monica_6 $out/storage
    ln -s /run/monica_6 $out/bootstrap/cache
    # What `php artisan storage:link` makes, which can't write here.
    ln -s /var/lib/monica_6/app/public $out/public/storage
    runHook postInstall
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
