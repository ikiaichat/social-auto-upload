#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SAU_REPO_DIR="${SAU_REPO_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"

run_sau() {
  (
    cd "$SAU_REPO_DIR"
    uv run sau "$@"
  )
}

# Upload one clip-factory video to Xiaohongshu via social-auto-upload CLI.
# Cron-safe defaults:
# - skip interactive login by default
# - do not force headed browser by default
#
# Usage:
#   scripts/upload_latest_clip_factory_to_xiaohongshu.sh
#   scripts/upload_latest_clip_factory_to_xiaohongshu.sh --file /abs/path/to/video.mp4 --title "标题" --desc "描述"
#   ACCOUNT=13967108777 VIDEO_FILE=/abs/path.mp4 TITLE="标题" DESC="描述" scripts/upload_latest_clip_factory_to_xiaohongshu.sh

ACCOUNT="${ACCOUNT:-13967108777}"
CLIP_FACTORY_VIDEOS_DIR="${CLIP_FACTORY_VIDEOS_DIR:-/home/fengmr/projj/github.com/ikiaichat/clip-factory/storage/videos}"
VIDEO_FILE="${VIDEO_FILE:-}"
TITLE="${TITLE:-}"
DESC="${DESC:-clip-factory 最新生成视频自动上传}"
SKIP_LOGIN="${SKIP_LOGIN:-1}"
DRY_RUN="${DRY_RUN:-0}"
HEADED="${HEADED:-0}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --account)
      ACCOUNT="${2:-}"
      shift 2
      ;;
    --title)
      TITLE="${2:-}"
      shift 2
      ;;
    --desc)
      DESC="${2:-}"
      shift 2
      ;;
    --videos-dir)
      CLIP_FACTORY_VIDEOS_DIR="${2:-}"
      shift 2
      ;;
    --file)
      VIDEO_FILE="${2:-}"
      shift 2
      ;;
    --skip-login)
      SKIP_LOGIN=1
      shift
      ;;
    --allow-login)
      SKIP_LOGIN=0
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --headed)
      HEADED=1
      shift
      ;;
    --headless)
      HEADED=0
      shift
      ;;
    -h|--help)
      sed -n '1,90p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

if [[ -z "$ACCOUNT" ]]; then
  echo "--account cannot be empty" >&2
  exit 1
fi

if [[ -n "$VIDEO_FILE" ]]; then
  if [[ ! -f "$VIDEO_FILE" ]]; then
    echo "--file not found: $VIDEO_FILE" >&2
    exit 1
  fi
  LATEST_VIDEO="$VIDEO_FILE"
else
  if [[ ! -d "$CLIP_FACTORY_VIDEOS_DIR" ]]; then
    echo "videos dir not found: $CLIP_FACTORY_VIDEOS_DIR" >&2
    exit 1
  fi

  LATEST_VIDEO="$(find "$CLIP_FACTORY_VIDEOS_DIR" -maxdepth 1 -type f -name '*.mp4' -printf '%T@ %p\n' | sort -nr | head -n1 | cut -d' ' -f2-)"

  if [[ -z "$LATEST_VIDEO" ]]; then
    echo "No mp4 found in: $CLIP_FACTORY_VIDEOS_DIR" >&2
    exit 1
  fi

  if [[ ! -f "$LATEST_VIDEO" ]]; then
    echo "Latest video path invalid: $LATEST_VIDEO" >&2
    exit 1
  fi
fi

if [[ -z "$TITLE" ]]; then
  TITLE="clip-factory 自动视频 $(date '+%Y-%m-%d %H:%M')"
fi

echo "[INFO] account      : $ACCOUNT"
echo "[INFO] latest video : $LATEST_VIDEO"
echo "[INFO] title        : $TITLE"
echo "[INFO] desc         : $DESC"
echo "[INFO] skip login   : $SKIP_LOGIN"
echo "[INFO] headed       : $HEADED"

UPLOAD_FLAGS=()
if [[ "$HEADED" -eq 1 ]]; then
  UPLOAD_FLAGS+=(--headed)
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[DRY-RUN] would run: uv run sau xiaohongshu check --account $ACCOUNT"
  if [[ "$SKIP_LOGIN" -eq 0 ]]; then
    echo "[DRY-RUN] if needed: uv run sau xiaohongshu login --account $ACCOUNT ${UPLOAD_FLAGS[*]}"
  else
    echo "[DRY-RUN] cookie invalid => fail fast (skip login)"
  fi
  echo "[DRY-RUN] would run: uv run sau xiaohongshu upload-video --account $ACCOUNT --file $LATEST_VIDEO --title <...> --desc <...> ${UPLOAD_FLAGS[*]}"
  exit 0
fi

echo "[INFO] check cookie status..."
if run_sau xiaohongshu check --account "$ACCOUNT" >/tmp/sau_xiaohongshu_check.log 2>&1; then
  echo "[INFO] cookie valid (check passed)"
else
  echo "[WARN] check failed, details:"
  tail -n 5 /tmp/sau_xiaohongshu_check.log || true
  if [[ "$SKIP_LOGIN" -eq 0 ]]; then
    echo "[INFO] run login..."
    run_sau xiaohongshu login --account "$ACCOUNT" "${UPLOAD_FLAGS[@]}"
  else
    echo "[ERROR] cookie invalid and SKIP_LOGIN=1, abort for scheduler safety" >&2
    exit 2
  fi
fi

echo "[INFO] upload video ..."
run_sau xiaohongshu upload-video \
  --account "$ACCOUNT" \
  --file "$LATEST_VIDEO" \
  --title "$TITLE" \
  --desc "$DESC" \
  "${UPLOAD_FLAGS[@]}"

echo "[DONE] upload command finished"
