#!/usr/bin/env bash
# Sign a reviewed CI bundle, or build an unsigned bundle locally first.
set -euo pipefail
: "${TURNIERE_UPLOAD_STORE:?Set an absolute path to the upload keystore outside this checkout}"
[[ "$TURNIERE_UPLOAD_STORE" == /* && -f "$TURNIERE_UPLOAD_STORE" ]] || { echo "Missing keystore"; exit 2; }
input=${1:-}
if [[ "$input" == *.aab && -f "$input" ]]; then
    bundle="$(cd "$(dirname "$input")" && pwd)/$(basename "$input")"
elif [[ "$input" =~ ^[1-9][0-9]{0,9}$ ]] && (( 10#$input <= 2100000000 )); then
    cd "$(dirname "$0")/.."
    ./gradlew --no-daemon :core:test :app:lintRelease :app:bundleRelease "-PversionCode=$input"
    bundle="$PWD/app/build/outputs/bundle/release/app-release.aab"
else
    echo "Pass an unsigned .aab path or a positive version code for a local build."
    exit 2
fi
export LC_ALL=C
entries=$(jar tf "$bundle")
grep -Fxq 'base/manifest/AndroidManifest.xml' <<< "$entries" || { echo "Invalid bundle"; exit 2; }
if grep -Eiq '^META-INF/[^/]+\.(SF|RSA|DSA|EC)$' <<< "$entries"; then
    echo "This bundle has already been signed."
    exit 2
fi
signed="${bundle%.aab}-signed.aab"
[[ ! -e "$signed" ]] || { echo "Move the existing signed file first: $signed"; exit 2; }
# jarsigner prompts on the terminal. Only local smoke tests use a throwaway password via env.
options=()
if [[ -n "${TURNIERE_STORE_PASSWORD:-}" ]]; then options+=(-storepass:env TURNIERE_STORE_PASSWORD); fi
jarsigner -keystore "$TURNIERE_UPLOAD_STORE" ${options[@]+"${options[@]}"} \
    -signedjar "$signed" "$bundle" "${TURNIERE_UPLOAD_ALIAS:-turniere}"
jarsigner -J-Duser.language=en -verify "$signed" | grep 'jar verified\.'
echo "Signed bundle: $signed"
shasum -a 256 "$signed"
