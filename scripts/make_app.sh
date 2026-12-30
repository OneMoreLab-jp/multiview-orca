#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# 手元だけの設定（git には入れない）。SIGN_IDENTITY と SCRATCH_PATH をここで指定できる。
# シェルとして実行せず、この2つで始まる行だけを文字どおりに読む（$ やバッククォートは展開しない）。
# 環境変数で指定されていれば、そちらを優先する。
if [ -f scripts/local.env ]; then
    env_sign="${SIGN_IDENTITY+set}"
    env_scratch="${SCRATCH_PATH+set}"
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"   # Windows の改行（CRLF）の CR を外す
        case "$line" in
            SIGN_IDENTITY=*|SCRATCH_PATH=*) ;;
            *) continue ;;
        esac
        key="${line%%=*}"
        value="${line#*=}"
        case "$value" in
            \"*\") value="${value#\"}"; value="${value%\"}" ;;
            \'*\') value="${value#\'}"; value="${value%\'}" ;;
        esac
        if [ "$key" = SIGN_IDENTITY ]; then
            [ -n "$env_sign" ] || SIGN_IDENTITY="$value"
        else
            [ -n "$env_scratch" ] || SCRATCH_PATH="$value"
        fi
    done < scripts/local.env
fi

APP="build/Multiview.app"
# 動いているあいだに作り直すと、外付けディスクなどでは古い中身を消し切れず .app が壊れることがある。
if pgrep -f "$APP/Contents/MacOS/" >/dev/null 2>&1; then
    echo "Multiview が動いています。メニューバーから終了してから、もう一度実行してください。" >&2
    exit 1
fi

# ビルドの置き場。日本語を含むパスの既定の .build ではコンパイラが落ちることがあるため、ASCII のパスにする。
SCRATCH="${SCRATCH_PATH:-${TMPDIR:-$HOME/Library/Caches}/multiview-build}"
swift build -c release --scratch-path "$SCRATCH"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

cp "$SCRATCH/release/Multiview" "$APP/Contents/MacOS/Multiview"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>jp.onemorelab.multiview</string>
    <key>CFBundleName</key>
    <string>Multiview</string>
    <key>CFBundleDisplayName</key>
    <string>Multiview</string>
    <key>CFBundleExecutable</key>
    <string>Multiview</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>NSHumanReadableCopyright</key>
    <string>© 2026 OneMore Lab</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
PLIST

# アクセシビリティの許可は「署名の条件(designated requirement)」で覚えられる。
# 自己署名の証明書で署名すると条件が「バンドルID ＋ 証明書」になり、作り直しても許可が外れない。
# 使う証明書の名前は SIGN_IDENTITY で指定する。指定しなければアドホック署名にする。
# 自己署名は「信頼」していないので -v(有効なものだけ)では出てこない。-v を付けずに探す。
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
# パイプにすると pipefail で取りこぼすことがあるので、いったん変数に受ける。
IDENTITIES="$(security find-identity -p codesigning 2>/dev/null || true)"
if [ -n "$SIGN_IDENTITY" ] && grep -qF "\"$SIGN_IDENTITY\"" <<<"$IDENTITIES"; then
    codesign --force --options runtime --sign "$SIGN_IDENTITY" "$APP"
    echo "署名: $SIGN_IDENTITY(自己署名)"
else
    if [ -n "$SIGN_IDENTITY" ]; then
        echo "注意: 証明書「$SIGN_IDENTITY」が見つかりません。" >&2
    fi
    codesign --force --options runtime --sign - "$APP"
    echo "注意: アドホック署名です。作り直すたびにアクセシビリティの許可を付け直す必要があります。"
fi

echo "Built: $APP"
echo "起動: open \"$APP\""
echo "初回は、システム設定でアクセシビリティを許可してください。"
