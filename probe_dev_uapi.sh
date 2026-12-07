#!/bin/bash
# =============================================================================
# SONDE ciblée (sans compilation) : où est le protocole UAPI dans la branche
# "dev" de KernelSU-Next (puisque uapi/supercall.h n'a pas été trouvé là où
# on l'attendait), et "next"/"main" existent-elles sous un autre nom ?
# Écrit output/probe-dev-uapi.txt
# =============================================================================
set -e

ROOT_DIR="$(pwd)"
OUT_DIR="$ROOT_DIR/output"
mkdir -p "$OUT_DIR"
REPORT="$OUT_DIR/probe-dev-uapi.txt"
: > "$REPORT"

log() { echo "$@" | tee -a "$REPORT"; }

OFFICIAL_URL="https://github.com/KernelSU-Next/KernelSU-Next.git"

WORK="/tmp/dev_uapi_probe"
rm -rf "$WORK"
mkdir -p "$WORK"
cd "$WORK"

log "=== Liste complète des branches/tags du dépôt (sans filtre) ==="
git ls-remote --heads --tags "$OFFICIAL_URL" 2>&1 | tee -a "$REPORT"
log ""

log "=== Clonage de la branche 'dev' (complet, pas de --depth) ==="
git clone "$OFFICIAL_URL" --branch dev repo_dev >> "$REPORT" 2>&1
cd repo_dev
log "commit : $(git log -1 --format='%H %cI %s')"
log ""

log "=== Recherche de KERNEL_SU_UAPI_VERSION partout dans l'arbre ==="
grep -rn "KERNEL_SU_UAPI_VERSION" . --include="*.h" --include="*.rs" --include="*.toml" 2>/dev/null | tee -a "$REPORT" || log "  rien trouvé"
log ""

log "=== Arborescence autour de 'uapi' / 'ksu_uapi' ==="
find . -iname "*uapi*" -maxdepth 6 2>/dev/null | sort | tee -a "$REPORT"
log ""

log "=== Contenu de userspace/ksud/Cargo.toml (dépendances) ==="
cat userspace/ksud/Cargo.toml 2>/dev/null | tee -a "$REPORT" || log "  absent"
log ""

log "=== Recherche d'un Cargo.toml de workspace référençant un crate ksu_uapi ==="
find . -iname "Cargo.toml" 2>/dev/null | xargs grep -l "ksu_uapi" 2>/dev/null | tee -a "$REPORT" || log "  aucun"
grep -rn "ksu_uapi" --include="Cargo.toml" . 2>/dev/null | tee -a "$REPORT" || true
log ""

log "=== Est-ce que 'dev' contient aussi le driver (kernel/) avec son propre uapi ? ==="
find . -maxdepth 3 -iname "kernel" -o -iname "drivers" 2>/dev/null | tee -a "$REPORT"
find . -path "*/kernel/*" -iname "supercall.h" 2>/dev/null | tee -a "$REPORT" || log "  pas de supercall.h sous kernel/"

cd "$ROOT_DIR"
log ""
log "=== FIN ==="
