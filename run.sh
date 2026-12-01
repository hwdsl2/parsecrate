#!/bin/bash
#
# Docker script to configure and start a ParseCrate document parsing server
#
# DO NOT RUN THIS SCRIPT ON YOUR PC OR MAC! THIS IS ONLY MEANT TO BE RUN
# IN A CONTAINER!
#
# This file is part of ParseCrate image, available at:
# https://github.com/hwdsl2/parsecrate
#
# Copyright (C) 2026 Lin Song <linsongui@gmail.com>
#
# This work is licensed under the MIT License
# See: https://opensource.org/licenses/MIT

# Preserve the base image PATH (sclorg convention: /opt/app-root/bin is on PATH)
export PATH="/opt/app-root/bin:${PATH}"

exiterr()  { echo "Error: $1" >&2; exit 1; }
nospaces() { printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'; }
noquotes() { printf '%s' "$1" | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'$/\1/"; }

check_port() {
  printf '%s' "$1" | tr -d '\n' | grep -Eq '^[0-9]+$' \
  && [ "$1" -ge 1 ] && [ "$1" -le 65535 ]
}

check_ip() {
  IP_REGEX='^(([0-9]|[1-9][0-9]|1[0-9]{2}|2[0-4][0-9]|25[0-5])\.){3}([0-9]|[1-9][0-9]|1[0-9]{2}|2[0-4][0-9]|25[0-5])$'
  printf '%s' "$1" | tr -d '\n' | grep -Eq "$IP_REGEX"
}

fetch_public_ip() {
  local ip_addr ip_url
  for ip_url in https://ipv4.icanhazip.com https://api.ipify.org; do
    ip_addr=$(curl -q -4fsS --max-time 10 "$ip_url" 2>/dev/null) || continue
    ip_addr=${ip_addr%$'\r'}
    [[ "$ip_addr" != *$'\n'* && "$ip_addr" != *$'\r'* ]] || continue
    if check_ip "$ip_addr"; then
      printf '%s' "$ip_addr"
      return 0
    fi
  done
  return 1
}

# Source bind-mounted env file if present (takes precedence over --env-file)
if [ -f /docling.env ]; then
  # shellcheck disable=SC1091
  . /docling.env
fi

if [ ! -f "/.dockerenv" ] && [ ! -f "/run/.containerenv" ] \
  && [ -z "$KUBERNETES_SERVICE_HOST" ] \
  && ! head -n 1 /proc/1/sched 2>/dev/null | grep -q '^run\.sh '; then
  exiterr "This script ONLY runs in a container (e.g. Docker, Podman)."
fi

DOCLING_API_KEY_WAS_SET=${DOCLING_API_KEY+x}

# Resolve explicit external inputs before normalization or persistent writes.
# Begin secret-file helpers
# Optional external inputs only. Legacy saved-key readers remain in the caller.

secret_error() { printf 'Error: %s\n' "$1" >&2; exit 1; }

secret_resolve() {
  local name="$1" kind="$2" file_name="${1}_FILE" path value LC_ALL=C header_pattern='^[ -~]+$'
  printf -v "${name}_FROM_FILE" '%s' ''
  [[ ${!file_name+x} ]] || return 0
  [[ ! ${!name+x} ]] || secret_error "$file_name conflicts with $name (even when empty)."
  path=${!file_name}
  [[ -n "$path" ]] || secret_error "$file_name must name a nonempty file path."
  [[ -f "$path" && -r "$path" && -s "$path" ]] \
    || secret_error "$file_name must name a readable, nonempty regular file."
  # read retains terminal newlines; a successful NUL-delimited read detects NUL
  # before Bash can silently discard it. Never source or evaluate secret bytes.
  if IFS= read -r -d '' value < "$path"; then
    secret_error "$file_name contains a NUL byte."
  fi
  while [[ "$value" == *$'\n' ]]; do
    value=${value%$'\n'}
    value=${value%$'\r'}
  done
  [[ -n "$value" && "$value" != *[[:cntrl:]]* ]] \
    || secret_error "$file_name must contain one nonempty line without control characters."
  # Bearer transports use RFC 6750 b64token; passwords and URLs are text.
  if [[ "$kind" == bearer && ! "$value" =~ ^[A-Za-z0-9._~+/-]+=*$ ]]; then
    secret_error "$file_name must contain a single HTTP bearer token."
  fi
  if [[ "$kind" == header && ( ! "$value" =~ $header_pattern || "$value" == ' '* || "$value" == *' ' ) ]]; then
    secret_error "$file_name must contain ASCII header data without leading or trailing spaces."
  fi
  printf -v "$name" '%s' "$value"
  printf -v "${name}_FROM_FILE" '%s' 1
  export "${name?}"
}

# A private startup snapshot lets docker exec helpers read the running key even
# after the source changes. The directory is image-owned, outside data volumes.
# /run is not assumed to be tmpfs. No live rotation or background work occurs.
secret_snapshot() {
  local directory="$1" name="$2" value="$3" enabled="$4" temporary
  if [[ "$enabled" != 1 ]]; then
    rm -f -- "$directory/$name" || secret_error "Cannot clear previous runtime secret."
    return 0
  fi
  [[ -d "$directory" && ! -L "$directory" ]] \
    || secret_error "Private runtime secret directory is unavailable."
  chmod 700 "$directory" || secret_error "Cannot secure runtime secret directory."
  temporary=$(mktemp "$directory/.secret.XXXXXX") \
    || secret_error "Cannot prepare runtime secret."
  if ! printf '%s' "$value" > "$temporary" || ! chmod 600 "$temporary" \
    || ! mv -f -- "$temporary" "$directory/$name"; then
    rm -f -- "$temporary"
    secret_error "Cannot save runtime secret."
  fi
}
# End secret-file helpers

secret_resolve DOCLING_API_KEY header

# Read and sanitize environment variables
DOCLING_PORT=$(nospaces "$DOCLING_PORT")
DOCLING_PORT=$(noquotes "$DOCLING_PORT")
if [ "${DOCLING_API_KEY_FROM_FILE:-}" != 1 ]; then
  DOCLING_API_KEY=$(nospaces "$DOCLING_API_KEY")
  DOCLING_API_KEY=$(noquotes "$DOCLING_API_KEY")
fi
DOCLING_LOG_LEVEL=$(nospaces "$DOCLING_LOG_LEVEL")
DOCLING_LOG_LEVEL=$(noquotes "$DOCLING_LOG_LEVEL")
DOCLING_WORKERS=$(nospaces "$DOCLING_WORKERS")
DOCLING_WORKERS=$(noquotes "$DOCLING_WORKERS")
DOCLING_ENABLE_UI=$(nospaces "$DOCLING_ENABLE_UI")
DOCLING_ENABLE_UI=$(noquotes "$DOCLING_ENABLE_UI")
DOCLING_MAX_PAGES=$(nospaces "$DOCLING_MAX_PAGES")
DOCLING_MAX_PAGES=$(noquotes "$DOCLING_MAX_PAGES")
DOCLING_MAX_FILE_SIZE=$(nospaces "$DOCLING_MAX_FILE_SIZE")
DOCLING_MAX_FILE_SIZE=$(noquotes "$DOCLING_MAX_FILE_SIZE")
DOCLING_DEVICE=$(nospaces "$DOCLING_DEVICE")
DOCLING_DEVICE=$(noquotes "$DOCLING_DEVICE")
DOCLING_LOCAL_ONLY=$(nospaces "$DOCLING_LOCAL_ONLY")
DOCLING_LOCAL_ONLY=$(noquotes "$DOCLING_LOCAL_ONLY")

# Apply defaults
[ -z "$DOCLING_PORT" ]      && DOCLING_PORT=5001
[ -z "$DOCLING_LOG_LEVEL" ] && DOCLING_LOG_LEVEL=INFO
[ -z "$DOCLING_WORKERS" ]   && DOCLING_WORKERS=1
[ -z "$DOCLING_ENABLE_UI" ] && DOCLING_ENABLE_UI=false
[ -z "$DOCLING_DEVICE" ]    && DOCLING_DEVICE=cpu

# Validate port
if ! check_port "$DOCLING_PORT"; then
  exiterr "DOCLING_PORT must be an integer between 1 and 65535."
fi

# Validate log level
case "$DOCLING_LOG_LEVEL" in
  DEBUG|INFO|WARNING|ERROR) ;;
  *) exiterr "DOCLING_LOG_LEVEL must be one of: DEBUG, INFO, WARNING, ERROR." ;;
esac

# Validate workers
if ! printf '%s' "$DOCLING_WORKERS" | grep -Eq '^[1-9][0-9]*$'; then
  exiterr "DOCLING_WORKERS must be a positive integer."
fi

# Validate enable UI
case "$DOCLING_ENABLE_UI" in
  true|false) ;;
  *) exiterr "DOCLING_ENABLE_UI must be one of: true, false." ;;
esac

# Validate device
case "$DOCLING_DEVICE" in
  cpu|cuda) ;;
  auto)
    if [ -e /dev/nvidia0 ] || nvidia-smi >/dev/null 2>&1; then
      DOCLING_DEVICE=cuda
    else
      DOCLING_DEVICE=cpu
    fi
    ;;
  *) exiterr "DOCLING_DEVICE must be one of: cpu, cuda, auto." ;;
esac

# Validate max pages
if [ -n "$DOCLING_MAX_PAGES" ]; then
  if ! printf '%s' "$DOCLING_MAX_PAGES" | grep -Eq '^[1-9][0-9]*$'; then
    exiterr "DOCLING_MAX_PAGES must be a positive integer."
  fi
fi

# Validate max file size
if [ -n "$DOCLING_MAX_FILE_SIZE" ]; then
  if ! printf '%s' "$DOCLING_MAX_FILE_SIZE" | grep -Eq '^[1-9][0-9]*$'; then
    exiterr "DOCLING_MAX_FILE_SIZE must be a positive integer (bytes)."
  fi
fi

mkdir -p /var/lib/docling 2>/dev/null || true

DATA_DIR="/var/lib/docling"
API_KEY_FILE="${DATA_DIR}/.api_key"
AUTH_ENABLED_FILE="${DATA_DIR}/.auth_enabled"
AUTO_API_KEY_MARKER="${DATA_DIR}/.auto_api_key_created"
USAGE_STATE_DIR="${DATA_DIR}/.docling-usage"
USAGE_BASE_URL=${DOCLING_USAGE_BASE_URL:-https://github.com/hwdsl2/ai-stack-extras/releases/download/v1.0.0}
data_mounted=false
data_existing=false

if grep -q " ${DATA_DIR} " /proc/mounts 2>/dev/null; then
  data_mounted=true
fi
if $data_mounted && find "$DATA_DIR" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null | grep -q .; then
  data_existing=true
fi

usage_arch() {
  local arch
  arch=$(uname -m 2>/dev/null || printf 'unknown')
  case "$arch" in
    x86_64|amd64) printf 'amd64' ;;
    aarch64|arm64) printf 'arm64' ;;
    *) printf 'other' ;;
  esac
}

fetch_usage_asset() {
  local asset base_url
  asset=$1
  base_url=${USAGE_BASE_URL%/}
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --max-time 5 --retry 1 --retry-max-time 7 -o - "$base_url/$asset" >/dev/null 2>&1
  elif command -v wget >/dev/null 2>&1; then
    wget -q -T 5 -O /dev/null "$base_url/$asset" >/dev/null 2>&1
  else
    return 1
  fi
}

usage_valid_version() {
  case "$1" in
    ''|*[!A-Za-z0-9._:+-]*) return 1 ;;
  esac
  [ "${#1}" -le 128 ]
}

usage_valid_time() {
  case "$1" in
    ''|*[!0-9]*|0[0-9]*) return 1 ;;
  esac
  [ "${#1}" -le 10 ]
}

usage_read_version() (
  [ -e "$1" ] || return 0
  [ -f "$1" ] && [ -r "$1" ] || return 1
  usage_version=$(head -c 256 "$1" | tr '\000' '?') || return 1
  [ "${#usage_version}" -lt 256 ] || return 1
  usage_version=$(printf '%s' "$usage_version" | tr -d '[:space:]') || return 1
  [ -z "$usage_version" ] || usage_valid_version "$usage_version" || return 1
  printf '%s' "$usage_version"
)

usage_write_state() (
  # The temporary file and the destination are in the same directory.
  usage_temp=$(mktemp .usage.XXXXXX) || return 1
  trap 'rm -f -- "$usage_temp"' 0
  printf '%s\n' "$3" > "$usage_temp" &&
    chmod "$2" "$usage_temp" &&
    mv -fT -- "$usage_temp" "$1"
)

usage_asset_allowed() (
  usage_candidate=$1
  shift
  for usage_label do
    case "$usage_candidate" in
      "$usage_deploy-$usage_label"|"$usage_upgrade-$usage_label") return 0 ;;
    esac
  done
  return 1
)

report_usage_stream() (
  usage_marker=$1 usage_build=$2 usage_existing=$3 usage_disabled=$4
  usage_deploy=$5 usage_upgrade=$6 usage_labels=$7
  shift 6
  usage_pending="${usage_marker%.version}.pending"
  usage_lock="${usage_marker%.version}.lock"
  export LC_ALL=C
  umask 077

  [ ! -L "$USAGE_STATE_DIR" ] || return 0
  if [ "$usage_disabled" = 1 ] && [ ! -e "$USAGE_STATE_DIR/$usage_pending" ] &&
      [ ! -L "$USAGE_STATE_DIR/$usage_pending" ]; then
    return 0
  fi
  mkdir -p -- "$USAGE_STATE_DIR" && CDPATH='' cd -- "$USAGE_STATE_DIR" || return 0
  # Keep the lock inode in place and let the kernel release it at exit.
  if command -v flock >/dev/null 2>&1; then
    [ ! -L "$usage_lock" ] && mkdir -p -- "$usage_lock" || return 0
    usage_lock_file="$usage_lock/lock"
    [ ! -L "$usage_lock_file" ] && { [ ! -e "$usage_lock_file" ] || [ -f "$usage_lock_file" ]; } || return 0
    exec 9>> "$usage_lock_file" || return 0
    flock -n 9 || return 0
  fi

  if [ "$usage_disabled" = 1 ]; then
    rm -f -- "$usage_pending"
    return 0
  fi

  usage_valid_version "$usage_build" || return 0
  [ ! -L "$usage_marker" ] || return 0
  usage_previous=$(usage_read_version "$usage_marker") || return 0
  usage_current_asset=
  if [ "$usage_build" != "$usage_previous" ]; then
    if [ -z "$usage_previous" ] && [ "$usage_existing" = false ]; then
      usage_current_asset="$usage_deploy-$usage_labels"
    else
      usage_current_asset="$usage_upgrade-$usage_labels"
    fi
  fi

  usage_report_build=$usage_build
  usage_report_asset=$usage_current_asset
  usage_last_attempt=
  [ ! -L "$usage_pending" ] || return 0
  if [ -e "$usage_pending" ]; then
    [ -f "$usage_pending" ] && [ -r "$usage_pending" ] || return 0
    # The sentinel preserves trailing newlines for the one-line format check.
    usage_record=$(
      head -c 512 "$usage_pending" | tr '\000' '?'
      printf '.'
    ) || return 0
    IFS='|' read -r usage_format usage_saved_build usage_saved_previous usage_saved_asset usage_saved_time <<EOF_PENDING
$usage_record
EOF_PENDING
    [ "$usage_format" = 1 ] &&
      [ "$usage_record" = "$usage_format|$usage_saved_build|$usage_saved_previous|$usage_saved_asset|$usage_saved_time
." ] &&
      usage_valid_version "$usage_saved_build" &&
      { [ -z "$usage_saved_previous" ] || usage_valid_version "$usage_saved_previous"; } &&
      usage_asset_allowed "$usage_saved_asset" "$@" &&
      usage_valid_time "$usage_saved_time" || return 0

    if [ "$usage_previous" = "$usage_saved_build" ] || [ "$usage_previous" != "$usage_saved_previous" ]; then
      # A previous send or an older image already wrote a newer marker.
      rm -f -- "$usage_pending" || return 0
    else
      usage_report_build=$usage_saved_build
      usage_report_asset=$usage_saved_asset
      usage_last_attempt=$usage_saved_time
    fi
  fi
  [ -n "$usage_report_asset" ] || return 0

  usage_now=$(date +%s) && usage_valid_time "$usage_now" || return 0
  if [ -n "$usage_last_attempt" ]; then
    if [ "$usage_now" -lt "$usage_last_attempt" ]; then
      # Rebase the cooldown if the system clock moved backwards.
      usage_write_state "$usage_pending" 0600 "1|$usage_report_build|$usage_previous|$usage_report_asset|$usage_now"
      return 0
    fi
    [ "$((usage_now - usage_last_attempt))" -ge 900 ] || return 0
  fi
  usage_write_state "$usage_pending" 0600 "1|$usage_report_build|$usage_previous|$usage_report_asset|$usage_now" || return 0

  usage_delivered=false
  # Keep the lock in this shell, even if the client starts another process.
  if fetch_usage_asset "$usage_report_asset" 9<&-; then
    usage_delivered=true
  fi
  # An older image does not take this lock. Respect any marker it advanced.
  [ ! -L "$usage_marker" ] || return 0
  usage_after=$(usage_read_version "$usage_marker") || return 0
  [ "$usage_after" = "$usage_previous" ] || return 0

  if $usage_delivered; then
    usage_write_state "$usage_marker" 0644 "$usage_report_build" && rm -f -- "$usage_pending"
  elif [ "$usage_report_build" != "$usage_build" ] && [ -n "$usage_current_asset" ]; then
    # Give the old report its next attempt before letting a new build replace it.
    usage_write_state "$usage_pending" 0600 "1|$usage_build|$usage_previous|$usage_current_asset|$usage_now"
  fi
  return 0
) 2>/dev/null

report_usage_counts() {
  local current_version accel arch
  $data_mounted || return 0

  current_version="${IMAGE_FLAVOR:-unknown}-${IMAGE_VER:-unknown}"
  case "${IMAGE_FLAVOR:-}" in
    cuda) accel=cuda ;;
    *) accel=cpu ;;
  esac
  arch=$(usage_arch)
  report_usage_stream "docling.version" "$current_version" "$data_existing" \
    "${DOCLING_DISABLE_USAGE_COUNTS:-0}" cu-v1-docling-deploy cu-v1-docling-upgrade "$accel-$arch" \
    cpu-amd64 cpu-arm64 cpu-other cuda-amd64 cuda-arm64 cuda-other || true
}

if [ "${DOCLING_API_KEY_FROM_FILE:-}" = 1 ]; then
  : # Keep the existing persistent key for rollback to legacy sources.
elif [ -n "$DOCLING_API_KEY" ]; then
  printf '%s' "$DOCLING_API_KEY" > "$API_KEY_FILE" 2>/dev/null || true
  chmod 600 "$API_KEY_FILE" 2>/dev/null || true
elif [ -z "$DOCLING_API_KEY_WAS_SET" ] && [ -f "$API_KEY_FILE" ]; then
  DOCLING_API_KEY=$(cat "$API_KEY_FILE")
elif [ -z "$DOCLING_API_KEY_WAS_SET" ] && $data_mounted && ! $data_existing; then
  DOCLING_API_KEY="docling-$(head -c 32 /dev/urandom | od -A n -t x1 | tr -d ' \n' | head -c 48)"
  printf '%s' "$DOCLING_API_KEY" > "$API_KEY_FILE" 2>/dev/null || true
  chmod 600 "$API_KEY_FILE" 2>/dev/null || true
  printf '%s\n' "true" > "$AUTO_API_KEY_MARKER" 2>/dev/null || true
  chmod 600 "$AUTO_API_KEY_MARKER" 2>/dev/null || true
fi
if [ -n "$DOCLING_API_KEY" ]; then
  printf '%s' "1" > "$AUTH_ENABLED_FILE" 2>/dev/null || true
else
  printf '%s' "0" > "$AUTH_ENABLED_FILE" 2>/dev/null || true
fi

# Map our simplified env vars to upstream docling-serve env vars
export UVICORN_PORT="$DOCLING_PORT"
export UVICORN_HOST="0.0.0.0"
export DOCLING_SERVE_LOG_LEVEL="$DOCLING_LOG_LEVEL"

if [ "$DOCLING_WORKERS" -gt 1 ]; then
  export UVICORN_WORKERS="$DOCLING_WORKERS"
fi

if [ "$DOCLING_ENABLE_UI" = "true" ]; then
  export DOCLING_SERVE_ENABLE_UI=1
fi

if [ -n "$DOCLING_API_KEY" ]; then
  export DOCLING_SERVE_API_KEY="$DOCLING_API_KEY"
fi

if [ -n "$DOCLING_MAX_PAGES" ]; then
  export DOCLING_SERVE_MAX_NUM_PAGES="$DOCLING_MAX_PAGES"
fi

if [ -n "$DOCLING_MAX_FILE_SIZE" ]; then
  export DOCLING_SERVE_MAX_FILE_SIZE="$DOCLING_MAX_FILE_SIZE"
fi

# Enable management endpoints for docling_manage --version
export DOCLING_SERVE_ENABLE_MANAGEMENT_ENDPOINTS=true

# Point HuggingFace Hub at the persistent Docker volume for runtime downloads
export HF_HOME=/var/lib/docling

# Set offline flag for HuggingFace Hub libraries if local-only mode is enabled
if [ -n "$DOCLING_LOCAL_ONLY" ]; then
  export HF_HUB_OFFLINE=1
fi

secret_snapshot /run/docling-secrets api_key "$DOCLING_API_KEY" "${DOCLING_API_KEY_FROM_FILE:-}"

# Determine server address for display
public_ip=$(fetch_public_ip) || public_ip=""
if check_ip "$public_ip"; then
  server_addr="$public_ip"
else
  server_addr="<server ip>"
fi

# Persist config values so docling_manage can read them without the env file
printf '%s' "$DOCLING_PORT" > /var/lib/docling/.port 2>/dev/null || true
printf '%s' "$server_addr"  > /var/lib/docling/.server_addr 2>/dev/null || true

echo
echo "ParseCrate - https://github.com/hwdsl2/parsecrate"

if ! grep -q " /var/lib/docling " /proc/mounts 2>/dev/null; then
  echo
  echo "Note: /var/lib/docling is not mounted. Runtime data will be lost on"
  echo "      container removal. Mount a Docker volume at /var/lib/docling"
  echo "      to persist data across container restarts."
  if [ -z "$DOCLING_API_KEY" ] && [ -z "$DOCLING_API_KEY_WAS_SET" ]; then
    echo "      API key authentication was not auto-enabled because the"
    echo "      data directory is not persistent."
  fi
elif [ -z "$DOCLING_API_KEY" ] && [ -z "$DOCLING_API_KEY_WAS_SET" ] && $data_existing; then
  echo
  echo "Warning: Existing ParseCrate data was found but no API key is configured."
  echo "         Preserving no-auth behavior for backward compatibility."
  echo "         Set DOCLING_API_KEY to enable authentication."
fi

echo
echo "Starting ParseCrate document parsing server..."
echo "  Port:      $DOCLING_PORT"
echo "  Device:    $DOCLING_DEVICE"
echo "  Log level: $DOCLING_LOG_LEVEL"
echo "  Workers:   $DOCLING_WORKERS"
if [ "$DOCLING_ENABLE_UI" = "true" ]; then
  echo "  UI:        enabled"
fi
if [ -n "$DOCLING_LOCAL_ONLY" ]; then
  echo "  Mode:      local-only (no HuggingFace downloads)"
fi
echo

# Graceful shutdown — registered before starting the server so any SIGTERM
# received during the model-loading startup phase is handled cleanly.
cleanup() {
  echo
  echo "Stopping ParseCrate server..."
  kill "${DOCLING_PID:-}" 2>/dev/null
  wait "${DOCLING_PID:-}" 2>/dev/null
  exit 0
}
trap cleanup INT TERM

# Start the docling-serve server in the background
docling-serve run &
DOCLING_PID=$!

# Wait for the server to become ready.
# Allow up to 600 seconds — model loading on first start can take several minutes,
# especially on systems with limited CPU/memory.
wait_for_server() {
  local i=0
  while [ "$i" -lt 600 ]; do
    if ! kill -0 "$DOCLING_PID" 2>/dev/null; then
      return 1
    fi
    # /ready returns 503 until models are loaded, then 200
    if curl -sf "http://127.0.0.1:${DOCLING_PORT}/ready" >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
    i=$((i + 1))
  done
  return 1
}

if ! wait_for_server; then
  if ! kill -0 "$DOCLING_PID" 2>/dev/null; then
    echo "Error: ParseCrate server failed to start. Check the container logs for details." >&2
  else
    echo "Error: ParseCrate server did not become ready within 600 seconds." >&2
    kill "$DOCLING_PID" 2>/dev/null
  fi
  exit 1
fi

report_usage_counts

echo
echo "==========================================================="
echo " ParseCrate document parsing server is ready"
echo "==========================================================="
echo " Endpoint: http://${server_addr}:${DOCLING_PORT}"
echo "==========================================================="
echo
echo "Convert a document (from URL):"
echo "  curl -X POST http://${server_addr}:${DOCLING_PORT}/v1/convert/source \\"
if [ -n "$DOCLING_API_KEY" ]; then
  echo "    -H \"X-Api-Key: <api-key>\" \\"
fi
echo "    -H 'Content-Type: application/json' \\"
echo "    -d '{\"sources\": [{\"kind\": \"http\", \"url\": \"https://arxiv.org/pdf/2501.17887\"}]}'"
echo
if [ -n "$DOCLING_API_KEY" ]; then
  echo "API key authentication is enabled."
  echo "Replace <api-key> with the key from: docker exec <container> docling_manage --getkey"
  echo
fi
echo "Interactive API docs: http://${server_addr}:${DOCLING_PORT}/docs"
if [ "$DOCLING_ENABLE_UI" = "true" ]; then
  echo "UI playground:        http://${server_addr}:${DOCLING_PORT}/ui"
fi
echo
echo "To set up HTTPS, see: Using a reverse proxy"
echo "  https://github.com/hwdsl2/parsecrate#using-a-reverse-proxy"
echo
echo "Setup complete."
echo

# Wait for the server process to exit
wait "$DOCLING_PID"
