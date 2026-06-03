#!/bin/bash
# 게임 효과음 생성기 — jsfxr CLI wrapper
# 사용법: ./generate_sfx.sh <프리셋> <출력파일.wav>
# 프리셋: pickup, laser, explosion, powerup, hit, jump, hurt

JSFXR_DIR="$(dirname "$0")/jsfxr"
OUTPUT_DIR="$(dirname "$0")/../assets/audio/sfx"
mkdir -p "$OUTPUT_DIR"

if [ $# -lt 2 ]; then
  echo "Usage: $0 <preset> <output.wav>"
  echo "Presets: pickup, laser, explosion, powerup, hit, jump, hurt, blip, click"
  echo ""
  echo "Example:"
  echo "  $0 pickup sfx_reel_in.wav"
  exit 1
fi

PRESET=$1
OUTPUT="$OUTPUT_DIR/$2"
shift 2

node "$JSFXR_DIR/sfxr-to-wav" --preset "$PRESET" "$@" > "$OUTPUT"
echo "✅ 생성됨: $OUTPUT ($(du -h "$OUTPUT" | cut -f1))"
