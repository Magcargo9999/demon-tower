#!/usr/bin/env bash
# 리눅스(클라우드 작업 환경)에 Godot과 내보내기 템플릿을 설치한다. 이미 있으면 건너뛴다.
# 윈도우에서 직접 열어 볼 때는 godotengine.org에서 같은 버전의 Godot을 받으면 된다(설치 필요 없음).
set -euo pipefail
VERSION="4.8"
BASE="https://github.com/godotengine/godot/releases/download/${VERSION}-stable"
TEMPLATES="$HOME/.local/share/godot/export_templates/${VERSION}.stable"

if ! command -v godot >/dev/null || ! godot --version | grep -q "^${VERSION}\.stable"; then
  tmp=$(mktemp -d)
  curl -sSfL -o "$tmp/godot.zip" "$BASE/Godot_v${VERSION}-stable_linux.x86_64.zip"
  unzip -oq "$tmp/godot.zip" -d "$tmp"
  SUDO=""; [ -w /usr/local/bin ] || SUDO="sudo"
  $SUDO install -m 755 "$tmp/Godot_v${VERSION}-stable_linux.x86_64" /usr/local/bin/godot
  rm -rf "$tmp"
fi

if [ ! -f "$TEMPLATES/web_nothreads_release.zip" ] || [ ! -f "$TEMPLATES/windows_release_x86_64.exe" ]; then
  tmp=$(mktemp -d)
  curl -sSfL -o "$tmp/templates.tpz" "$BASE/Godot_v${VERSION}-stable_export_templates.tpz"   # 약 1.3GB
  mkdir -p "$TEMPLATES"
  unzip -oqj "$tmp/templates.tpz" 'templates/version.txt' 'templates/web_*' 'templates/windows_*x86_64*' -d "$TEMPLATES"
  rm -rf "$tmp"
fi
godot --version
