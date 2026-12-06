#!/bin/bash
# =============================================================================
# SONDE (sans compilation) : état des branches KernelSU-Next
# But : savoir si un protocole UAPI 6 existe pour un noyau non-GKI 4.19,
#       et comparer avec la branche "legacy" (UAPI 5) actuellement utilisée.
# Ne compile rien. Écrit un rapport texte dans output/probe-uapi6.txt
# =============================================================================
set -e

OUT="output"
mkdir -p "$OUT"
REPORT="$OUT/probe-uapi6.txt"
: > "$REPORT"

log() { echo "$@" | tee -a "$REPORT"; }

log "=== SONDE KernelSU-Next / UAPI ==="
log "Date: $(date -u)"
log ""

# ---------------------------------------------------------------------------
# Dépôts et branches à vérifier
# ---------------------------------------------------------------------------
declare -A REPOS=(
  ["official"]="https://github.com/KernelSU-Next/KernelSU-Next.git"
  ["sidex15"]="https://github.com/sidex15/KernelSU-Next.git"
)

BRANCHES_OFFICIAL=(legacy legacy-susfs main dev dev-susfs next)
BRANCHES_SIDEX15=(legacy-susfs-v2 next-non-gki-susfs v3.4.0-legacy-susfs-v2)

WORK="/tmp/ksun_probe"
rm -rf "$WORK"
mkdir -p "$WORK"
cd "$WORK"

probe_repo_branches() {
  local name="$1" url="$2"
  shift 2
  local branches=("$@")

  log "--- Dépôt: $name ($url) ---"
  log "Liste des références distantes (branches/tags contenant un des mots-clés) :"
  if ! git ls-remote --heads --tags "$url" > "${name}_refs.txt" 2>>"$REPORT"; then
    log "  ❌ git ls-remote a échoué pour $url (dépôt inaccessible ou réseau bloqué)"
    log ""
    return
  fi
  grep -E "legacy|susfs|uapi|next|dev" "${name}_refs.txt" | sed 's/^/    /' | tee -a "$REPORT" || true
  log ""

  for b in "${branches[@]}"; do
    log "  >> Branche/tag candidat: $b"
    SHA=$(grep -E "refs/(heads|tags)/${b}$" "${name}_refs.txt" | awk '{print $1}' | head -1)
    if [ -z "$SHA" ]; then
      log "     absent de ce dépôt"
      continue
    fi
    log "     commit distant: $SHA"

    rm -rf "${name}_${b}"
    if ! git clone --depth=1 --branch "$b" "$url" "${name}_${b}" >> "$REPORT" 2>&1; then
      log "     ❌ clone impossible (branche protégée, renommée, ou dépôt privé)"
      continue
    fi

    cd "${name}_${b}"
    log "     commit local : $(git log -1 --format='%H %cI %s' 2>/dev/null || echo inconnu)"

    # --- Recherche du fichier UAPI et du numéro de protocole ---
    UAPI_FILE=$(find . -maxdepth 6 -iname "kernelsu.h" -path "*uapi*" 2>/dev/null | head -1)
    if [ -z "$UAPI_FILE" ]; then
      UAPI_FILE=$(find . -maxdepth 6 -iname "ksu.h" 2>/dev/null | head -1)
    fi
    if [ -n "$UAPI_FILE" ]; then
      log "     fichier UAPI trouvé: $UAPI_FILE"
      grep -nE "KERNEL_SU_VERSION|KSU_VERSION|#define.*VERSION" "$UAPI_FILE" | head -10 | sed 's/^/       /' | tee -a "../$REPORT" >/dev/null
      grep -nE "KERNEL_SU_VERSION|KSU_VERSION|#define.*VERSION" "$UAPI_FILE" | head -10
    else
      log "     ⚠️ aucun fichier uapi/kernelsu.h ou ksu.h trouvé (structure différente)"
    fi

    # --- Numéro de protocole si présent ailleurs (supercall / dispatch) ---
    grep -rnE "PROTOCOL|UAPI_VERSION" --include="*.h" --include="*.c" . 2>/dev/null | head -5 | sed 's/^/       /' | tee -a "../$REPORT" >/dev/null

    # --- Support SuSFS natif dans ce driver ? ---
    if grep -rqE "KSU_SUSFS" --include="Kconfig" . 2>/dev/null; then
      log "     ✅ Kconfig contient des options KSU_SUSFS (SuSFS intégré au driver)"
    else
      log "     ⚠️ aucune option KSU_SUSFS dans le Kconfig de ce driver"
    fi

    # --- Signes explicites de compatibilité 4.19 / non-GKI ---
    if grep -rqiE "4\.19|non-gki|non_gki|legacy" README.md 2>/dev/null; then
      log "     ✅ le README mentionne 4.19 / non-GKI / legacy"
    else
      log "     ⚠️ le README ne mentionne pas 4.19/non-GKI explicitement"
    fi

    cd "$WORK"
    log ""
  done
  log ""
}

probe_repo_branches "official" "${REPOS[official]}" "${BRANCHES_OFFICIAL[@]}"
probe_repo_branches "sidex15"  "${REPOS[sidex15]}"  "${BRANCHES_SIDEX15[@]}"

log "=== FIN DE LA SONDE ==="
log "Rapport complet : $REPORT"
cat "$REPORT"
