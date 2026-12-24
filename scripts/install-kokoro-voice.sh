#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
destination="$HOME/Library/Application Support/ArtaleCoolTimerVoice"
uv="${UV_BIN:-uv}"
command -v "$uv" >/dev/null || { printf '%s\n' 'Install uv first, or set UV_BIN to its absolute path.' >&2; exit 1; }
mkdir -p "$destination"
rm -f "$destination/ready"
export UV_PYTHON_INSTALL_DIR="$destination/python"
export UV_CACHE_DIR="$destination/installer-cache"
export HF_HOME="$destination/models"
export HF_HUB_DISABLE_XET=1
"$uv" venv --python 3.12 --allow-existing "$destination/runtime"
python="$destination/runtime/bin/python3"
"$uv" pip install --python "$python" 'kokoro==0.9.4' 'misaki[zh]' soundfile
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
for voice in zf_xiaoxiao zf_xiaoyi zm_yunxi; do
  printf '[{"text":"白蛇五秒。","path":"%s/%s.wav"}]\n' "$work" "$voice" > "$work/job.json"
  "$python" "$root/CooldownTimer/kokoro-worker.txt" "$voice" 1 "$work/job.json"
  test -s "$work/$voice.wav"
  rm "$work/$voice.wav"
  HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 "$python" "$root/CooldownTimer/kokoro-worker.txt" "$voice" 1 "$work/job.json"
  test -s "$work/$voice.wav"
done
touch "$destination/ready"
printf '%s\n' 'Kokoro voice pack is ready. Reopen Artale Cooldown Timer.'
