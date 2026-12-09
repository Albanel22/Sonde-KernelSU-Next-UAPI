#!/bin/bash
# =============================================================================
# SONDE (sans compilation) : userspace/ksud a-t-il existé sur la branche
# "legacy" elle-même avant d'en être retiré ? Si oui, c'est la meilleure
# source possible (même branche que le driver = mêmes capacités réelles).
# Écrit output/probe-legacy-ksud-history.txt
# =============================================================================
set -e

ROOT_DIR="$(pwd)"
OUT_DIR="$ROOT_DIR/output"
mkdir -p "$OUT_DIR"
REPORT="$OUT_DIR/probe-legacy-ksud-history.txt"
: > "$REPORT"

log() { echo "$@" | tee -a "$REPORT"; }

OFFICIAL_URL="https://github.com/KernelSU-Next/KernelSU-Next.git"
WORK="/tmp/legacy_ksud_history"
rm -rf "$WORK"
mkdir -p "$WORK"
cd "$WORK"

log "=== Clonage complet de 'legacy' (historique entier) ==="
git clone --branch legacy "$OFFICIAL_URL" repo >> "$REPORT" 2>&1
cd repo

log ""
log "=== Dernier commit où userspace/ksud existait sur legacy (log -- <path>) ==="
git log --oneline -- userspace/ksud | tee -a "$REPORT" | head -20

LAST_WITH_KSUD=$(git log --oneline -- userspace/ksud | head -1 | awk '{print $1}')
if [ -z "$LAST_WITH_KSUD" ]; then
    log "❌ userspace/ksud n'a JAMAIS existé sur legacy (même avant) : impasse, il faudra une autre stratégie"
else
    log ""
    log "✅ dernier commit avec userspace/ksud sur legacy : $LAST_WITH_KSUD"
    git show --stat "$LAST_WITH_KSUD" | head -20 | tee -a "$REPORT"
    log ""
    log "--- Date de ce commit et commit suivant (celui qui l'a retiré) ---"
    git log -1 --format='%H %cI %s' "$LAST_WITH_KSUD" | tee -a "$REPORT"
    NEXT=$(git log --oneline --ancestry-path "$LAST_WITH_KSUD"..legacy -- userspace/ksud | tail -1 | awk '{print $1}')
    REMOVER=$(git log --oneline --reverse --ancestry-path "$LAST_WITH_KSUD"..HEAD | head -1 | awk '{print $1}')
    if [ -n "$REMOVER" ]; then
        log "commit qui suit (potentiellement celui qui retire userspace/ksud) : $REMOVER"
        git show --stat "$REMOVER" | head -20 | tee -a "$REPORT"
    fi

    log ""
    log "=== UAPI déclarée à ce commit ($LAST_WITH_KSUD) ==="
    git checkout -q "$LAST_WITH_KSUD"
    UAPI_FILE=$(find . -path "*/uapi/supercall.h" -type f 2>/dev/null | head -1)
    if [ -n "$UAPI_FILE" ]; then
        grep -nE "KERNEL_SU_UAPI_VERSION" "$UAPI_FILE" | tee -a "$REPORT"
    else
        log "⚠️ uapi/supercall.h introuvable à ce commit"
    fi
    log ""
    log "userspace/ksud/Cargo.toml présent : $([ -f userspace/ksud/Cargo.toml ] && echo oui || echo non)"
fi

log ""
log "=== Pour comparaison : commit actuel épinglé du driver (e5f5ec99) est-il un ancêtre ou un descendant de $LAST_WITH_KSUD ? ==="
if [ -n "$LAST_WITH_KSUD" ]; then
    git merge-base --is-ancestor "$LAST_WITH_KSUD" e5f5ec998de88b9fc43c62cff8f7ae12d3f4800a 2>/dev/null \
        && log "  $LAST_WITH_KSUD est un ANCÊTRE de e5f5ec99 (donc plus ancien, compatible dans le sens driver >= ksud)" \
        || log "  $LAST_WITH_KSUD n'est PAS un ancêtre direct de e5f5ec99 (vérifier manuellement)"
fi

cd "$ROOT_DIR"
log ""
log "=== FIN ==="
