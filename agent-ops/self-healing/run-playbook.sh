#!/usr/bin/env bash
# 조건부 자가 치유(Self-Healing) 화이트리스트 실행기 + ntfy 자동 보고
set -euo pipefail

ACTION="${1:-}"
TARGET_HOST="${2:-}"
TARGET_CONTAINER="${3:-}"
REASON="${4:-unspecified alert}"
NTFY_URL="${NTFY_URL:-http://10.10.10.30:8090/homelab-agent}"

# 보호 대상 하드 차단 검증
case "$TARGET_HOST" in
  truenas|n100-pbs|ucg-fiber|usw-xg-8|vm-infra-state)
    echo "[DENIED] Target '${TARGET_HOST}' is protected by policy.yaml. Create a Git PR instead." >&2
    exit 2
    ;;
esac

case "$TARGET_CONTAINER" in
  openbao|garage-s3)
    echo "[DENIED] Container '${TARGET_CONTAINER}' is Layer-0 state infrastructure." >&2
    exit 2
    ;;
esac

LOCK_DIR="/tmp/homelab-selfheal-locks"
mkdir -p "$LOCK_DIR"
LOCK_FILE="${LOCK_DIR}/${ACTION}_${TARGET_HOST}_${TARGET_CONTAINER}.lock"

# 60분 쿨다운 검증 (무한 재시작 루프 방지)
if [[ -f "$LOCK_FILE" ]] && [[ $(( $(date +%s) - $(stat -c %Y "$LOCK_FILE") )) -lt 3600 ]]; then
  echo "[COOLDOWN] Action already executed within the last 60 minutes. Escalate to Git PR." >&2
  exit 3
fi

touch "$LOCK_FILE"

case "$ACTION" in
  restart-unhealthy-container)
    ssh -o BatchMode=yes "$TARGET_HOST" "docker restart '$TARGET_CONTAINER'"
    MSG="[Self-Healing] Restarted container '${TARGET_CONTAINER}' on '${TARGET_HOST}'. Reason: ${REASON}"
    ;;
  prune-temp-docker-cache)
    ssh -o BatchMode=yes "$TARGET_HOST" "docker image prune -f && docker builder prune -f"
    MSG="[Self-Healing] Pruned temporary Docker cache (volumes untouched) on '${TARGET_HOST}'. Reason: ${REASON}"
    ;;
  *)
    echo "[DENIED] Unknown action '${ACTION}'. Only allowlisted playbooks are permitted." >&2
    exit 2
    ;;
esac

curl -fsS -H "Title: Homelab Ops Agent" -d "$MSG" "$NTFY_URL" >/dev/null || true
echo "$MSG"
