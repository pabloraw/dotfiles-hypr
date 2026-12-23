#!/usr/bin/env bash
# herdr-app: retira un worktree en una sola llamada. Devuelve esta sesión al space del repo, cierra
# el space del worktree y quita el checkout.
#
#   app-retirar.sh --path <ruta del worktree>
#
# ANTES de llamarlo: la limpieza propia del proyecto desde dentro (p. ej. db-local.sh retirar) y
# `ExitWorktree(action: "keep")`. Nunca borra la rama ni usa --force. Para sin tocar nada si el
# árbol está sucio o si hay otro agente trabajando en ese space.
#
# Salida: progreso en stderr; en stdout un único JSON con {ok, removed, terminal, space_id,
# leftovers}. Si falla: {ok:false, stage, error, terminal}.

set -uo pipefail

WT="" DESTINO=""
fail() { jq -n --arg stage "$STAGE" --arg error "$1" --arg t "$ME" '{ok:false, stage:$stage, error:$error, terminal:$t}'; exit 1; }
source "$(dirname "${BASH_SOURCE[0]}")/app-comun.sh"

while [ $# -gt 0 ]; do
  case "$1" in
    --path) [ $# -ge 2 ] || { echo "falta el valor de --path" >&2; exit 2; }; WT="$2"; shift 2 ;;
    *) echo "argumento desconocido: $1" >&2; exit 2 ;;
  esac
done

exigir_app
[ -n "$WT" ] || fail "uso: app-retirar.sh --path <ruta del worktree>"

STAGE="localizar"
WT="$(cd "$WT" 2>/dev/null && pwd -P)" || fail "no existe la ruta"
[ "$(git -C "$WT" rev-parse --show-toplevel 2>/dev/null)" = "$WT" ] || fail "$WT no es la raíz de un checkout de git"
COMMON="$(git -C "$WT" rev-parse --path-format=absolute --git-common-dir)"
REPO="${COMMON%/.git}"
[ "$REPO" != "$WT" ] && [ "$COMMON" = "$REPO/.git" ] || fail "$WT no es un worktree enlazado"

STAGE="comprobar-limpio"
DIRTY="$(git -C "$WT" status --porcelain 2>/dev/null)" || fail "no se puede leer el estado git de $WT"
[ -z "$DIRTY" ] || fail "el worktree tiene cambios sin commitear; no se retira: $(printf '%s' "$DIRTY" | head -10 | tr '\n' ';')"

STAGE="comprobar-space"
leer_spaces
MIO="$(space_de "$ME")"
ORIGEN="$(hc get "$ME" --json 2>/dev/null | jq -r '.labels["worktree.origen"] // empty')"
# El space del worktree: el que nació en su carpeta. Si no, el de esta sesión, siempre que se mudara.
WT_SPACE="$(space_en "$WT")"
[ -n "$WT_SPACE" ] || { [ -n "$ORIGEN" ] && [ "$ORIGEN" != "$MIO" ] && WT_SPACE="$MIO"; }
if [ -n "$WT_SPACE" ]; then
  OTROS="$(agentes_de "$WT_SPACE" | tr '\n' ' ')"
  [ -z "$OTROS" ] || fail "hay otros agentes en el space del worktree ($OTROS); cerrarlo los mataría"
fi

STAGE="volver"
DESTINO="$MIO"
if [ -n "$WT_SPACE" ] && [ "$MIO" = "$WT_SPACE" ]; then
  if [ -n "$ORIGEN" ] && [ "$ORIGEN" != "$WT_SPACE" ] && existe_space "$ORIGEN"; then DESTINO="$ORIGEN"; else DESTINO="$(space_en "$REPO")"; fi
  ROOT_TAB=""
  if [ -z "$DESTINO" ]; then
    log "no hay space de $(basename "$REPO"): lo creo"
    ej herdr-app do space.new "$(jq -nc --arg f "$REPO" --arg n "$(basename "$REPO")" '{name:$n, folder:$f, machine:"", focus:false}')"
    DESTINO="$(jq -r '.space // empty' <<<"$OUT")"; ROOT_TAB="$(jq -r '.tab // empty' <<<"$OUT")"
    [ -n "$DESTINO" ] || fail "respuesta inesperada de space.new: $OUT"
    for _ in $(seq 40); do leer_spaces; existe_space "$DESTINO" && break; sleep 0.25; done
  fi
  log "devolviendo esta sesión al space del repo"
  mudarme_a "$DESTINO"
  [ -z "$ROOT_TAB" ] || ej herdr-app do tab.close "$(jq -nc --arg t "$ROOT_TAB" '{id:$t, confirmed:true}')"
fi
hc label "$ME" "worktree.origen=" >/dev/null 2>&1

STAGE="cerrar-space"
# Si esta sesión era la única, el space ya se cerró solo; si quedan shells, se van con él.
leer_spaces
if [ -n "$WT_SPACE" ] && [ "$WT_SPACE" != "$DESTINO" ] && existe_space "$WT_SPACE"; then
  ej herdr-app do space.close "$(jq -nc --arg s "$WT_SPACE" '{id:$s, confirmed:true}')"
fi
enfocarme

STAGE="retirar"
log "retirando $WT"
ej git -C "$REPO" worktree remove "$WT"

STAGE="restos"
# Lo que a veces sobrevive: .next de un servidor que seguía vivo o archivos de root creados por Docker.
LEFTOVERS="[]"
if [ -e "$WT" ]; then
  LEFTOVERS="$(find "$WT" -mindepth 1 -maxdepth 1 -printf '%f (%u)\n' 2>/dev/null | jq -R . | jq -s .)"
  log "quedan restos en $WT: $(jq -r 'join(", ")' <<<"$LEFTOVERS")"
fi

jq -n --arg wt "$WT" --arg t "$ME" --arg s "$DESTINO" --argjson left "$LEFTOVERS" \
  '{ok:true, removed:$wt, terminal:$t, space_id:$s, leftovers:$left}'
