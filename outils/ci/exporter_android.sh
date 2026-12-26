#!/usr/bin/env bash
# Prépare les textures du téléphone, puis construit et signe build/vigie.apk.
# Avec CLE_BASE64, CLE_ALIAS et CLE_MOT_DE_PASSE : vraie clé. Sans rien : clé temporaire, pour essai.
set -euo pipefail
: "${ANDROID_HOME:?}" "${JAVA_HOME:?}"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cle="$tmp/cle.keystore"

if [ -n "${CLE_BASE64:-}" ]; then
	if [ -z "${CLE_ALIAS:-}" ] || [ -z "${CLE_MOT_DE_PASSE:-}" ]; then
		echo "::error::Il manque ANDROID_KEYSTORE_USER ou ANDROID_KEYSTORE_PASSWORD dans les secrets."
		exit 1
	fi
	printf '%s' "$CLE_BASE64" | base64 -di > "$cle"
	echo "::notice::APK signé avec la clé du projet."
else
	CLE_ALIAS=essai
	CLE_MOT_DE_PASSE=$(openssl rand -hex 16)
	MDP="$CLE_MOT_DE_PASSE" "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$cle" -alias "$CLE_ALIAS" \
		-storepass:env MDP -keypass:env MDP -keyalg RSA -keysize 2048 -validity 30 -dname "CN=VIGIE essai"
	echo "::notice::APK d'essai : clé temporaire, il ne met pas à jour un jeu déjà installé."
fi

reglages=~/.config/godot/editor_settings-4.8.tres
mkdir -p "$(dirname "$reglages")"
cat > "$reglages" <<FIN
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/java_sdk_path = "$JAVA_HOME"
FIN

godot --headless --path . -s outils/textures_mobiles.gd
mkdir -p build
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$cle"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$CLE_ALIAS"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$CLE_MOT_DE_PASSE"
godot --headless --path . --export-release Android build/vigie.apk

"$ANDROID_HOME/build-tools/36.1.0/apksigner" verify --print-certs build/vigie.apk
prevues=$(find textures_mobiles -name '*.etc' | wc -l)
presentes=$(unzip -l build/vigie.apk | grep -c 'textures_mobiles/.*\.etc$' || true)
echo "Textures du téléphone : $presentes sur $prevues"
[ "$prevues" -gt 0 ] && [ "$presentes" -eq "$prevues" ]
