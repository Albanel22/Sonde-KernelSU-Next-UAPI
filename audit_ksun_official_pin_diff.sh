#!/bin/bash
# =============================================================================
# AUDIT (sans compilation) : compare le driver KernelSU-Next officiel
# entre l'ancien pin (465490a2, UAPI 5, build qui fonctionne) et le nouveau
# pin (e5f5ec99, branche legacy, UAPI 6) pour voir si les points d'accroche
# de la colle SuSFS existent encore et au même endroit.
# Écrit output/audit-pin-diff.txt
# =============================================================================
set -e

ROOT_DIR="$(pwd)"
OUT_DIR="$ROOT_DIR/output"
mkdir -p "$OUT_DIR"
REPORT="$OUT_DIR/audit-pin-diff.txt"
: > "$REPORT"

log() { echo "$@" | tee -a "$REPORT"; }

OFFICIAL_URL="https://github.com/KernelSU-Next/KernelSU-Next.git"
OLD_PIN="465490a2"
NEW_PIN="e5f5ec998de88b9fc43c62cff8f7ae12d3f4800a"

WORK="/tmp/ksun_pin_audit"
rm -rf "$WORK"
mkdir -p "$WORK"
cd "$WORK"

log "=== AUDIT comparaison driver KernelSU-Next officiel ==="
log "Ancien pin (build fonctionnel, UAPI 5) : $OLD_PIN"
log "Nouveau pin (branche legacy actuelle, UAPI 6) : $NEW_PIN"
log ""

log "--- Clonage complet du dépôt (historique entier, nécessaire pour retrouver l'ancien pin) ---"
if ! git clone "$OFFICIAL_URL" repo >> "$REPORT" 2>&1; then
  log "❌ clonage complet impossible (réseau ou dépôt inaccessible)"
  cd "$ROOT_DIR"
  exit 1
fi
cd repo

log ""
log "--- Résolution des deux pins dans l'historique local ---"
OLD_SHA=$(git rev-parse --verify "${OLD_PIN}^{commit}" 2>>"$REPORT") && log "  ancien pin résolu : $OLD_SHA" || log "  ❌ $OLD_PIN introuvable dans l'historique (commit perdu, branche réécrite, ou mauvaise référence)"
NEW_SHA=$(git rev-parse --verify "${NEW_PIN}^{commit}" 2>>"$REPORT") && log "  nouveau pin résolu : $NEW_SHA" || log "  ❌ $NEW_PIN introuvable dans l'historique"
log ""

cd "$WORK"
rm -rf old new

if [ -n "$OLD_SHA" ]; then
  git -C repo worktree add --detach "$WORK/old" "$OLD_SHA" >> "$REPORT" 2>&1 || log "❌ échec de l'extraction de l'ancien pin"
fi
if [ -n "$NEW_SHA" ]; then
  git -C repo worktree add --detach "$WORK/new" "$NEW_SHA" >> "$REPORT" 2>&1 || log "❌ échec de l'extraction du nouveau pin"
fi

log "=== Fichiers clés : présence et différences ==="

FILES=(
  "kernel/hook/setuid_hook.c"
  "kernel/supercall/dispatch.c"
  "kernel/supercall/supercall.c"
  "kernel/core/init.c"
  "uapi/supercall.h"
  "kernel/include/ksu.h"
)

for f in "${FILES[@]}"; do
  log ""
  log "--- $f ---"
  OLD_F="$WORK/old/$f"
  NEW_F="$WORK/new/$f"
  if [ ! -d "$WORK/old" ]; then
    log "  (ancien pin indisponible, comparaison impossible)"
    continue
  fi
  if [ ! -f "$OLD_F" ] && [ ! -f "$NEW_F" ]; then
    log "  absent des deux côtés"
    continue
  fi
  if [ ! -f "$OLD_F" ]; then
    log "  ⚠️ absent de l'ancien pin, présent dans le nouveau (fichier ajouté)"
    continue
  fi
  if [ ! -f "$NEW_F" ]; then
    log "  ❌ présent dans l'ancien pin, ABSENT du nouveau (fichier supprimé/déplacé)"
    continue
  fi
  if diff -q "$OLD_F" "$NEW_F" > /dev/null; then
    log "  ✅ identique entre les deux pins"
  else
    LINES=$(diff "$OLD_F" "$NEW_F" | wc -l)
    log "  ⚠️ différent ($LINES lignes de diff) — extrait ci-dessous"
    diff -u "$OLD_F" "$NEW_F" 2>/dev/null | head -60 | sed 's/^/    /' | tee -a "$REPORT" >/dev/null
  fi
done

log ""
log "=== Points d'accroche précis de la colle (recherche ciblée) ==="

check_anchor() {
  local label="$1" pattern="$2" file_glob="$3"
  log ""
  log "--- $label ---"
  if [ -d "$WORK/old" ]; then
    log "  ancien pin :"
    grep -rn "$pattern" "$WORK/old" --include="$file_glob" 2>/dev/null | sed 's/^/    /' | tee -a "$REPORT" >/dev/null
    grep -rqn "$pattern" "$WORK/old" --include="$file_glob" 2>/dev/null && log "    ✅ trouvé" || log "    ❌ absent"
  else
    log "  ancien pin : (indisponible)"
  fi
  log "  nouveau pin :"
  grep -rn "$pattern" "$WORK/new" --include="$file_glob" 2>/dev/null | sed 's/^/    /' | tee -a "$REPORT" >/dev/null
  grep -rqn "$pattern" "$WORK/new" --include="$file_glob" 2>/dev/null && log "    ✅ trouvé" || log "    ❌ absent"
}

check_anchor "ksu_handle_sys_reboot (aiguillage magic2)" "ksu_handle_sys_reboot" "*.c"
check_anchor "KSU_INSTALL_MAGIC1 / MAGIC2" "KSU_INSTALL_MAGIC" "*.h"
check_anchor "ksu_handle_setresuid (marquage démonté)" "ksu_handle_setresuid" "*.c"
check_anchor "disable_seccomp (si appelé au même endroit)" "disable_seccomp" "*.c"
check_anchor "ksu_handle_setresuid signature (old_uid/new_uid)" "ksu_handle_setresuid(uid_t" "*.c"

cd "$ROOT_DIR"
log ""
log "=== FIN DE L'AUDIT ==="
log "Rapport complet : $REPORT"
