#!/usr/bin/env bash
# Construit l'installateur Windows de Memora Prime : build/memora_prime/MemoraPrime-Setup-<version>.exe
# Prérequis : build Release Windows compilé et 7-Zip (7z.exe).
# Compile un petit installateur C# avec le compilateur .NET Framework intégré à
# Windows (csc.exe) : aucun téléchargement, tout est local.
set -euo pipefail
cd "$(dirname "$0")/.."
export MSYS2_ARG_CONV_EXCL='*'

VERSION=$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml | head -1)
if [ -z "$VERSION" ]; then echo "Version introuvable dans pubspec.yaml"; exit 1; fi
# Partie numérique pour AssemblyVersion (ex. 1.9.0-test -> 1.9.0)
NUM_VERSION="${VERSION%%-*}"

RELEASE="build/windows/x64/runner/Release"
if [ ! -f "$RELEASE/mnemo_app.exe" ]; then
  echo "Build Release introuvable : lance d'abord flutter build windows --release"; exit 1
fi

CSC="/c/Windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe"
if [ ! -x "$CSC" ]; then echo "Compilateur C# introuvable : $CSC"; exit 1; fi

if [ -n "${SEVENZIP:-}" ]; then SEVENZIP_BIN="$SEVENZIP"
elif command -v 7z >/dev/null 2>&1; then SEVENZIP_BIN=$(command -v 7z)
elif [ -x "/c/Program Files/7-Zip/7z.exe" ]; then SEVENZIP_BIN="/c/Program Files/7-Zip/7z.exe"
else echo "7z.exe introuvable (installe 7-Zip ou définis SEVENZIP)"; exit 1; fi

ROOT_W=$(pwd -W)
DIR_W="$ROOT_W\\build\\memora_prime"
ICON_W="$ROOT_W\\windows\\runner\\resources\\app_icon.ico"
OUT="build/memora_prime/MemoraPrime-Setup-${VERSION}.exe"

mkdir -p build/memora_prime
rm -f build/memora_prime/payload.zip build/memora_prime/InstallerInfo.cs build/memora_prime/MemoraPrimeUninstall.exe "$OUT"

cat > build/memora_prime/InstallerInfo.cs <<EOF
using System.Reflection;
[assembly: AssemblyVersion("${NUM_VERSION}.0")]
[assembly: AssemblyFileVersion("${NUM_VERSION}.0")]
[assembly: AssemblyInformationalVersion("${VERSION}")]
EOF

echo "--- archive de l'application"
( cd "$RELEASE" && "$SEVENZIP_BIN" a -tzip -mx=5 -mmt=5 -x!mnemo_app.exe.WebView2 -x!uninstall.exe "$DIR_W\\payload.zip" . > /dev/null )

echo "--- désinstalleur"
"$CSC" -nologo -codepage:65001 -target:winexe -optimize+ \
  "-out:$DIR_W\\MemoraPrimeUninstall.exe" \
  "-win32icon:$ICON_W" \
  -r:System.dll -r:System.Windows.Forms.dll -r:System.Drawing.dll \
  "$ROOT_W\\windows\\installer\\MemoraPrimeUninstall.cs" "$DIR_W\\InstallerInfo.cs"

echo "--- installateur"
OUT_W="$DIR_W\\MemoraPrime-Setup-${VERSION}.exe"
"$CSC" -nologo -codepage:65001 -target:winexe -optimize+ \
  "-out:$OUT_W" \
  "-win32icon:$ICON_W" \
  "-win32manifest:$ROOT_W\\windows\\installer\\app.manifest" \
  -r:System.dll -r:System.Core.dll -r:System.Windows.Forms.dll -r:System.Drawing.dll \
  -r:System.IO.Compression.dll -r:System.IO.Compression.FileSystem.dll \
  "-resource:$DIR_W\\payload.zip,payload.zip" \
  "-resource:$DIR_W\\MemoraPrimeUninstall.exe,uninstaller.bin" \
  "$ROOT_W\\windows\\installer\\MemoraPrimeSetup.cs" "$DIR_W\\InstallerInfo.cs"

echo "--- installateur prêt"
ls -l "$OUT"
sha256sum "$OUT"
