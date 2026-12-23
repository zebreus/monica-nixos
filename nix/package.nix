# Monica's release, which comes with its PHP dependencies and its built
# frontend. The store is read-only, so the folders that Monica writes to are
# links: storage to the state in /var/lib/monica, and Laravel's caches to
# /run/monica. ./module.nix makes both.
{
  lib,
  stdenvNoCC,
  fetchurl,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "monica";
  version = "6.0.0-preview.3";

  src = fetchurl {
    url = "https://github.com/monicahq/monica/releases/download/v${finalAttrs.version}/monica-v${finalAttrs.version}.tar.bz2";
    hash = "sha256-rCB8/43hibNnAIPTAUuWB273Oeh1FHThqprP1CyvAUQ=";
  };

  installPhase = ''
    cp -r . $out
    rm -r $out/storage $out/bootstrap/cache
    ln -s /var/lib/monica $out/storage
    ln -s /run/monica $out/bootstrap/cache
    # What `php artisan storage:link` makes, which can't write here.
    ln -s /var/lib/monica/app/public $out/public/storage
  '';

  meta = {
    description = "Personal relationship manager";
    homepage = "https://github.com/monicahq/monica";
    license = lib.licenses.agpl3Plus;
    platforms = lib.platforms.all;
  };
})
