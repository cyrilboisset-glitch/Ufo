#!/usr/bin/env bash
# Installe Godot dans ~/godot et, si MODELES est rempli, les modèles d'export nommés.
set -euo pipefail
VERSION=4.8
SOURCE="https://github.com/godotengine/godot/releases/download/$VERSION-stable"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

prendre() {
	curl -fsSL --retry 5 --retry-all-errors -o "$tmp/$1" "$SOURCE/$1"
	(cd "$tmp" && grep "  $1\$" SHA512-SUMS.txt | sha512sum -c -)
}

curl -fsSL --retry 5 --retry-all-errors -o "$tmp/SHA512-SUMS.txt" "$SOURCE/SHA512-SUMS.txt"
moteur="Godot_v$VERSION-stable_linux.x86_64"
prendre "$moteur.zip"
mkdir -p ~/godot
unzip -qo "$tmp/$moteur.zip" -d "$tmp"
mv "$tmp/$moteur" ~/godot/godot

if [ -n "${MODELES:-}" ]; then
	archive="Godot_v$VERSION-stable_export_templates.tpz"
	prendre "$archive"
	dossier=~/.local/share/godot/export_templates/$VERSION.stable
	mkdir -p "$dossier"
	fichiers=(templates/version.txt)
	for m in $MODELES; do fichiers+=("templates/$m"); done
	unzip -qoj "$tmp/$archive" "${fichiers[@]}" -d "$dossier"
fi
~/godot/godot --headless --version
