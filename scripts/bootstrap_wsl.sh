#!/usr/bin/env bash

# social-auto-upload WSL bootstrap script
# Covers: env setup + install + browser driver + CLI help checks

set -u

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PLAYWRIGHT_MIRROR="https://npmmirror.com/mirrors/playwright"

STEP_NAMES=()
STEP_STATUS=()
STEP_DETAIL=()

log() {
  printf "[%s] %s\n" "$(date '+%H:%M:%S')" "$*"
}

record_step() {
  local name="$1"
  local status="$2"
  local detail="$3"
  STEP_NAMES+=("$name")
  STEP_STATUS+=("$status")
  STEP_DETAIL+=("$detail")
}

run_step() {
  local name="$1"
  shift
  local cmd="$*"

  log "RUN  $name"
  if eval "$cmd"; then
    record_step "$name" "PASS" "$cmd"
    log "PASS $name"
    return 0
  else
    record_step "$name" "FAIL" "$cmd"
    log "FAIL $name"
    return 1
  fi
}

require_cmd() {
  local c="$1"
  if command -v "$c" >/dev/null 2>&1; then
    record_step "check command: $c" "PASS" "found"
    return 0
  else
    record_step "check command: $c" "FAIL" "not found"
    return 1
  fi
}

print_summary() {
  echo
  echo "================ Bootstrap Summary ================"
  local pass=0
  local fail=0

  for i in "${!STEP_NAMES[@]}"; do
    printf "%2d. [%-4s] %s\n" "$((i+1))" "${STEP_STATUS[$i]}" "${STEP_NAMES[$i]}"
    if [[ "${STEP_STATUS[$i]}" == "PASS" ]]; then
      ((pass+=1))
    else
      ((fail+=1))
      printf "    -> %s\n" "${STEP_DETAIL[$i]}"
    fi
  done

  echo "---------------------------------------------------"
  echo "PASS: $pass"
  echo "FAIL: $fail"
  echo "==================================================="

  if (( fail > 0 )); then
    return 1
  fi
  return 0
}

main() {
  cd "$PROJECT_ROOT" || {
    echo "Cannot enter project root: $PROJECT_ROOT"
    exit 1
  }

  log "Project root: $PROJECT_ROOT"

  # prerequisite checks
  require_cmd uv || true
  require_cmd bash || true

  # verify project markers
  if [[ -f "pyproject.toml" ]]; then
    record_step "check file: pyproject.toml" "PASS" "exists"
  else
    record_step "check file: pyproject.toml" "FAIL" "missing"
  fi

  if [[ -f "conf.example.py" ]]; then
    record_step "check file: conf.example.py" "PASS" "exists"
  else
    record_step "check file: conf.example.py" "FAIL" "missing"
  fi

  # step 1: create venv (idempotent)
  if [[ -d ".venv" ]]; then
    record_step "uv venv" "PASS" ".venv already exists"
  else
    run_step "uv venv" "uv venv" || true
  fi

  # step 2: activate venv
  if [[ -f ".venv/bin/activate" ]]; then
    # shellcheck disable=SC1091
    source .venv/bin/activate
    record_step "source .venv/bin/activate" "PASS" "activated"
  else
    record_step "source .venv/bin/activate" "FAIL" ".venv/bin/activate missing"
  fi

  # step 3: install editable package
  run_step "uv pip install -e ." "uv pip install -e ." || true

  # step 4: install patchright chromium (mirror first, fallback to default CDN)
  if PLAYWRIGHT_DOWNLOAD_HOST="$PLAYWRIGHT_MIRROR" patchright install chromium; then
    record_step "patchright install chromium (mirror)" "PASS" "PLAYWRIGHT_DOWNLOAD_HOST=$PLAYWRIGHT_MIRROR"
  else
    record_step "patchright install chromium (mirror)" "FAIL" "PLAYWRIGHT_DOWNLOAD_HOST=$PLAYWRIGHT_MIRROR"
    log "Mirror failed, retrying patchright install chromium without mirror..."
    if patchright install chromium; then
      record_step "patchright install chromium (default CDN fallback)" "PASS" "patchright install chromium"
    else
      record_step "patchright install chromium (default CDN fallback)" "FAIL" "patchright install chromium"
    fi
  fi

  # step 5: bootstrap conf.py
  if [[ -f "conf.py" ]]; then
    record_step "conf.py already exists" "PASS" "skip copy"
  else
    run_step "cp conf.example.py conf.py" "cp conf.example.py conf.py" || true
  fi

  # step 6: CLI verification
  run_step "sau --help" "sau --help >/dev/null" || true
  run_step "sau douyin --help" "sau douyin --help >/dev/null" || true
  run_step "sau kuaishou --help" "sau kuaishou --help >/dev/null" || true
  run_step "sau xiaohongshu --help" "sau xiaohongshu --help >/dev/null" || true
  run_step "sau bilibili --help" "sau bilibili --help >/dev/null" || true

  print_summary
}

main "$@"
