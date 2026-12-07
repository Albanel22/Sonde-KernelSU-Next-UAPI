#!/bin/bash
# =============================================================================
# SONDE (sans compilation) : où trouver un ksud (userspace) compatible
# protocole UAPI 6, pour accompagner le driver "legacy" désormais en UAPI 6.
# Écrit output/probe-ksud-source.txt
# =============================================================================
set -e

ROOT_DIR="$(pwd)"
OUT_DIR="$ROOT_DIR/output"
mkdir -p "$OUT_DIR"
REPORT="$OUT_DIR/probe-ksud-source.txt"
: > "$REPORT"

log() { echo "$@" | tee -a "$REPORT"; }

OFFICIAL_URL="https://github.com/KernelSU-Next/KernelSU-Next.git"
CANDIDATES=(legacy next main dev legacy-susfs dev-susfs v3.4.2 v3.4.3)

WORK="/tmp/ksud_probe"
rm -rf "$WORK"
mkdir -p "$WORK"
cd "$WORK"

log "=== SONDE : source de ksud par branche/tag ==="
log "Dépôt : $OFFICIAL_URL"
log ""

for ref in "${CANDIDATES[@]}"; do
  log "--- Candidat : $ref ---"
  rm -rf "repo_$ref"
  if ! git clone --depth=1 --branch "$ref" "$OFFICIAL_URL" "repo_$ref" >> "$REPORT" 2>&1; then
    log "  ❌ branche/tag introuvable ou clone impossible"
    log ""
    continue
  fi
  cd "repo_$ref"
  log "  commit : $(git log -1 --format='%H %cI' 2>/dev/null)"

  if [ -f "userspace/ksud/Cargo.toml" ]; then
    log "  ✅ userspace/ksud/Cargo.toml présent"
    VER=$(grep -m1 '^version' userspace/ksud/Cargo.toml 2>/dev/null || true)
    log "     $VER"
  else
    log "  ❌ userspace/ksud absent de cette réf"
  fi

  UAPI_FILE=$(find . -maxdepth 6 -path "*uapi/supercall.h" 2>/dev/null | head -1)
  if [ -n "$UAPI_FILE" ]; then
    PROTO=$(grep -E "^#define KERNEL_SU_UAPI_VERSION" "$UAPI_FILE" | awk '{print $3}')
    log "  protocole UAPI déclaré (driver) : ${PROTO:-inconnu}"
  else
    log "  ⚠️ uapi/supercall.h introuvable sur cette réf"
  fi

  # Le code Rust de ksud référence-t-il un numéro de protocole lui-même ?
  if [ -d "userspace/ksud" ]; then
    log "  recherche d'un numéro de protocole côté Rust :"
    grep -rniE "uapi_version|protocol.*version|min.*protocol" userspace/ksud/src 2>/dev/null | head -10 | sed 's/^/    /' | tee -a "$REPORT" >/dev/null
  fi

  cd "$WORK"
  log ""
done

log "=== FIN DE LA SONDE ==="
log "Conseil de lecture : retenir la première réf, dans l'ordre ci-dessus, qui a"
log "à la fois userspace/ksud ET un protocole UAPI = 6 (ou le plus proche possible"
log "de celui du driver 'legacy' épinglé actuellement : voir audit-*.txt du build)."
cd "$ROOT_DIR"
