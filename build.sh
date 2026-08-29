#!/bin/zsh
set -euo pipefail

APP_NAME="NoteAlong"
CONFIG="${1:-release}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT/build"
APP="$BUILD_DIR/$APP_NAME.app"
SIGN_IDENTITY="${NA_SIGN_IDENTITY:-NoteAlong Development}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

echo "==> Building ($CONFIG)"
swift build -c "$CONFIG"
BIN="$(swift build -c "$CONFIG" --show-bin-path)/$APP_NAME"

echo "==> Assembling bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/transcribe.py" "$APP/Contents/Resources/transcribe.py"
cp "$ROOT/Scripts/setup_venv.sh" "$APP/Contents/Resources/setup_venv.sh"

# Creates a stable self-signed code-signing identity once, in the login keychain.
# Every rebuild signs with the same certificate, so its code-signature stays
# stable and macOS Screen Recording permission is NOT revoked on each rebuild
# (unlike ad-hoc signing, whose signature changes every build).
ensure_identity() {
    if security find-identity -p codesigning "$KEYCHAIN" 2>/dev/null | grep -qF "$SIGN_IDENTITY"; then
        return 0
    fi

    echo "==> Creating self-signed code-signing identity '$SIGN_IDENTITY' (one-time)"
    local tmp
    tmp="$(mktemp -d)"

    cat > "$tmp/openssl.cnf" <<'EOF'
[req]
distinguished_name = dn
prompt = no
x509_extensions = ext

[dn]
CN = NoteAlong Development

[ext]
keyUsage = critical,digitalSignature
extendedKeyUsage = codeSigning
EOF

    openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
        -keyout "$tmp/key.pem" -out "$tmp/cert.pem" \
        -config "$tmp/openssl.cnf"

    local pw
    pw="$(openssl rand -hex 16)"
    openssl pkcs12 -export -legacy -out "$tmp/identity.p12" \
        -inkey "$tmp/key.pem" -in "$tmp/cert.pem" -passout "pass:$pw"
    security import "$tmp/identity.p12" -k "$KEYCHAIN" -P "$pw" -T /usr/bin/codesign
    rm -rf "$tmp"
}

echo "==> Ensuring stable code-signing identity"
ensure_identity

echo "==> Code signing (stable identity: $SIGN_IDENTITY)"
if codesign --force --deep -s "$SIGN_IDENTITY" "$APP" 2>/dev/null; then
    echo "==> Signed with stable identity: $SIGN_IDENTITY"
else
    echo "==> Stable identity unavailable; falling back to ad-hoc signing"
    codesign --force --deep -s - "$APP"
fi

echo "==> Done: $APP"
