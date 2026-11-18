#!/usr/bin/env bash
# Retira un worktree de herdr en una sola llamada: devuelve el pane de esta sesión al workspace
# del repo y luego quita el checkout.
#
#   retirar.sh --workspace <workspace del worktree>
#
# ANTES de llamarlo: la limpieza propia del proyecto desde dentro (p. ej. db-local.sh retirar) y
# `ExitWorktree(action: "keep")`. Nunca borra la rama ni usa --force: si el árbol está sucio, para
# sin tocar nada.
#
# Salida: progreso en stderr; en stdout un único JSON con {ok, removed, pane_id,
# parent_workspace_id, leftovers}. Si falla: {ok:false, stage, error, pane_id}.

set -uo pipefail

WT_WS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --workspace) WT_WS="$2"; shift 2 ;;
    *) echo "argumento desconocido: $1" >&2; exit 2 ;;
  esac
done

STAGE="inicio"
NEW_PANE=""
log() { printf '· %s\n' "$*" >&2; }
fail() { jq -n --arg stage "$STAGE" --arg error "$1" --arg pane "$NEW_PANE" '{ok:false, stage:$stage, error:$error, pane_id:$pane}'; exit 1; }

# Ejecuta un comando de herdr y deja su JSON en $OUT y el código de error (si lo hay) en $ERRCODE.
ERRF="$(mktemp)"; trap 'rm -f "$ERRF"' EXIT
OUT="" ERRCODE=""
hj_try() {
  ERRCODE=""
  if ! OUT="$("$@" 2>"$ERRF")"; then
    # herdr escribe el JSON de error en stderr.
    [ -s "$ERRF" ] && OUT="$(cat "$ERRF")"
    ERRCODE="$(jq -r '.error.code // empty' 2>/dev/null <<<"$OUT")"
    [ -n "$ERRCODE" ] || ERRCODE="desconocido"
    return 1
  fi
}
hj() {
  hj_try "$@" && return 0
  local msg; msg="$(jq -r '.error.code + ": " + .error.message' 2>/dev/null <<<"$OUT")"
  [ -n "$msg" ] || msg="$OUT"
  fail "$* -> $msg"
}

command -v jq >/dev/null || { echo '{"ok":false,"stage":"inicio","error":"falta jq"}'; exit 1; }
[ "${HERDR_ENV:-}" = 1 ] || fail "no estamos dentro de herdr (HERDR_ENV != 1)"
[ -n "$WT_WS" ] || fail "uso: retirar.sh --workspace <id del workspace del worktree>"

STAGE="localizar"
hj herdr workspace list; WSL="$OUT"
WT_INFO="$(jq -c --arg w "$WT_WS" '.result.workspaces[] | select(.workspace_id == $w)' <<<"$WSL")"
[ -n "$WT_INFO" ] || fail "no existe el workspace $WT_WS"
[ "$(jq -r '.worktree.is_linked_worktree' <<<"$WT_INFO")" = true ] \
  || fail "$WT_WS no figura como worktree enlazado (¿herdr lo ascendió a padre?). Retirarlo cerraría lo que cuelga de él: revísalo a mano"
WT="$(jq -r '.worktree.checkout_path' <<<"$WT_INFO")"
REPO="$(jq -r '.worktree.repo_root' <<<"$WT_INFO")"
REPO_KEY="$(jq -r '.worktree.repo_key' <<<"$WT_INFO")"
PARENTS="$(jq -r --arg k "$REPO_KEY" '[.result.workspaces[] | select(.worktree.repo_key == $k and .worktree.is_linked_worktree == false) | .workspace_id] | join(" ")' <<<"$WSL")"
PARENT="${PARENTS%% *}"
[ -n "$PARENT" ] || fail "no hay workspace padre de $(basename "$REPO"); regístralo antes (herdr worktree open --workspace <id> --path $REPO)"
[ "$PARENT" = "$PARENTS" ] || fail "hay varios workspaces que dicen ser el padre de $(basename "$REPO") ($PARENTS); revísalo a mano antes de retirar"

STAGE="comprobar-limpio"
DIRTY="$(git -C "$WT" status --porcelain 2>/dev/null)" || fail "no se puede leer el estado git de $WT"
[ -z "$DIRTY" ] || fail "el worktree tiene cambios sin commitear; no se retira: $(printf '%s' "$DIRTY" | head -10 | tr '\n' ';')"

STAGE="pane-actual"
hj herdr pane current --current
MY_PANE="$(jq -r '.result.pane.pane_id' <<<"$OUT")"
MY_WS="$(jq -r '.result.pane.workspace_id' <<<"$OUT")"
NEW_PANE="$MY_PANE"

STAGE="mover-pane"
if [ "$MY_WS" = "$WT_WS" ]; then
  log "devolviendo esta sesión a $PARENT"
  hj herdr pane move "$MY_PANE" --new-tab --workspace "$PARENT" --focus
  NEW_PANE="$(jq -r '.result.move_result.pane.pane_id' <<<"$OUT")"
fi

STAGE="retirar"
log "retirando $WT"
if ! hj_try herdr worktree remove --workspace "$WT_WS"; then
  if [ "$ERRCODE" = workspace_not_found ]; then
    # El workspace se cerró al sacar el único pane: quitamos el checkout con git (sin --force).
    git -C "$REPO" worktree remove "$WT" >&2 2>&1 || fail "git worktree remove se negó; hay trabajo sin integrar"
  else
    fail "herdr worktree remove -> $(jq -r '.error.code + ": " + .error.message' 2>/dev/null <<<"$OUT")"
  fi
fi

STAGE="restos"
# Lo que a veces sobrevive: .next de un servidor que seguía vivo o archivos de root creados por Docker.
LEFTOVERS="[]"
if [ -e "$WT" ]; then
  LEFTOVERS="$(find "$WT" -mindepth 1 -maxdepth 1 -printf '%f (%u)\n' 2>/dev/null | jq -R . | jq -s .)"
  log "quedan restos en $WT: $(jq -r 'join(", ")' <<<"$LEFTOVERS")"
fi

jq -n --arg wt "$WT" --arg pane "$NEW_PANE" --arg parent "$PARENT" --argjson left "$LEFTOVERS" \
  '{ok:true, removed:$wt, pane_id:$pane, parent_workspace_id:$parent, leftovers:$left}'
