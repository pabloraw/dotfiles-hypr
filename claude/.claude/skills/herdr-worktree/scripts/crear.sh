#!/usr/bin/env bash
# Crea un worktree de herdr y deja esta sesión dentro de su workspace, en una sola llamada.
#
#   crear.sh --repo <checkout principal> --branch <rama> --label "<desc corta>" \
#            [--base <ref>] [--source <skill>] [--tarea "<texto>"]
#
# Hace, en orden: fetch de la base, asegura el workspace padre del repo, `herdr worktree create`,
# copia lo gitignorado de `.worktreeinclude`, etiqueta la fila ($tarea), deja un pane de repuesto
# si el workspace de origen se iba a quedar vacío, mueve el pane de esta sesión al workspace nuevo
# y cierra el pane raíz del worktree.
#
# Lo único que queda para después es la llamada a herramienta `EnterWorktree(path)`: el pane ya
# está en su sitio, así que no hay ningún paso de herdr posterior.
#
# Salida: progreso en stderr; en stdout un único JSON con {ok, workspace_id, path, branch, base,
# pane_id, parent_workspace_id, copied, spare_tab}. Si falla: {ok:false, stage, error, state}.

set -uo pipefail

REPO="" BRANCH="" LABEL="" BASE="" SOURCE="herdr-worktree" TAREA=""
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) REPO="$2"; shift 2 ;;
    --branch) BRANCH="$2"; shift 2 ;;
    --label) LABEL="$2"; shift 2 ;;
    --base) BASE="$2"; shift 2 ;;
    --source) SOURCE="$2"; shift 2 ;;
    --tarea) TAREA="$2"; shift 2 ;;
    *) echo "argumento desconocido: $1" >&2; exit 2 ;;
  esac
done

STAGE="inicio"
WT_WS="" WT="" ROOT_PANE="" NEW_PANE="" PARENT="" SPARE="" COPIED="[]"

log() { printf '· %s\n' "$*" >&2; }
fail() {
  jq -n --arg stage "$STAGE" --arg error "$1" --arg ws "$WT_WS" --arg path "$WT" \
        --arg root "$ROOT_PANE" --arg pane "$NEW_PANE" --arg parent "$PARENT" \
    '{ok:false, stage:$stage, error:$error,
      state:{workspace_id:$ws, path:$path, root_pane_id:$root, pane_id:$pane, parent_workspace_id:$parent}}'
  exit 1
}
# Ejecuta un comando de herdr y deja su JSON en $OUT. Sin subshell: si falla, `fail` corta el script.
ERRF="$(mktemp)"; trap 'rm -f "$ERRF"' EXIT
OUT=""
hj() {
  if ! OUT="$("$@" 2>"$ERRF")"; then
    # herdr escribe el JSON de error en stderr.
    [ -s "$ERRF" ] && OUT="$(cat "$ERRF")"
    local msg; msg="$(jq -r '.error.code + ": " + .error.message' 2>/dev/null <<<"$OUT")"
    [ -n "$msg" ] || msg="$OUT"
    fail "$* -> $msg"
  fi
}

command -v jq >/dev/null || { echo '{"ok":false,"stage":"inicio","error":"falta jq"}'; exit 1; }
[ "${HERDR_ENV:-}" = 1 ] || fail "no estamos dentro de herdr (HERDR_ENV != 1)"
[ -n "$REPO" ] && [ -n "$BRANCH" ] && [ -n "$LABEL" ] || fail "uso: --repo, --branch y --label son obligatorios"
REPO="$(cd "$REPO" 2>/dev/null && pwd -P)" || fail "no existe el repo"
[ -n "$TAREA" ] || TAREA="$LABEL"

STAGE="comprobar-repo"
COMMON="$(git -C "$REPO" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || fail "$REPO no es un repo git"
[ "$COMMON" = "$REPO/.git" ] || fail "$REPO no es el checkout principal (git-common-dir = $COMMON)"
REPO_KEY="$REPO/.git"
if git -C "$REPO" show-ref --verify --quiet "refs/heads/$BRANCH"; then
  fail "la rama $BRANCH ya existe; para abrir un worktree existente usa herdr worktree open"
fi

STAGE="base"
if [ -z "$BASE" ]; then
  BASE="$(git -C "$REPO" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
  [ -n "$BASE" ] || BASE="origin/main"
fi
case "$BASE" in
  origin/*) log "fetch de $BASE"; git -C "$REPO" fetch -q origin "${BASE#origin/}" || fail "git fetch de $BASE falló" ;;
esac

STAGE="pane-actual"
hj herdr pane current --current; CUR="$OUT"
MY_PANE="$(jq -r '.result.pane.pane_id' <<<"$CUR")"
MY_WS="$(jq -r '.result.pane.workspace_id' <<<"$CUR")"
MY_CWD="$(jq -r '.result.pane.cwd' <<<"$CUR")"

STAGE="workspace-padre"
hj herdr workspace list; WSL="$OUT"
parent_of() { jq -r --arg k "$REPO_KEY" '[.result.workspaces[] | select(.worktree.repo_key == $k and .worktree.is_linked_worktree == false)] | .[0].workspace_id // empty' <<<"$1"; }
PARENT="$(parent_of "$WSL")"
if [ -z "$PARENT" ]; then
  # Registra como padre el workspace donde corre esta sesión (debe estar en el checkout principal).
  MY_LINKED="$(jq -r --arg w "$MY_WS" '.result.workspaces[] | select(.workspace_id == $w) | .worktree.is_linked_worktree // "none"' <<<"$WSL")"
  [ "$MY_LINKED" = "true" ] && fail "esta sesión está en un worktree; lanza la creación desde el workspace del repo principal"
  log "registrando $MY_WS como workspace padre de $(basename "$REPO")"
  hj herdr worktree open --workspace "$MY_WS" --path "$REPO" --no-focus
  hj herdr workspace list; WSL="$OUT"
  PARENT="$(parent_of "$WSL")"
  [ -n "$PARENT" ] || fail "no se pudo registrar un workspace padre para $REPO"
fi

STAGE="crear"
log "creando worktree $BRANCH desde $BASE"
hj herdr worktree create --cwd "$REPO" --branch "$BRANCH" --base "$BASE" --label "$LABEL" --no-focus; CREATED="$OUT"
WT_WS="$(jq -r '.result.workspace.workspace_id' <<<"$CREATED")"
WT="$(jq -r '.result.worktree.path' <<<"$CREATED")"
ROOT_PANE="$(jq -r '.result.root_pane.pane_id' <<<"$CREATED")"
[ -n "$WT_WS" ] && [ "$WT_WS" != null ] && [ -d "$WT" ] || fail "respuesta inesperada de worktree create"

STAGE="worktreeinclude"
if [ -f "$REPO/.worktreeinclude" ]; then
  copied=()
  while IFS= read -r patron; do
    # Solo lo gitignorado: lo versionado ya viene en el checkout.
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      mkdir -p "$WT/$(dirname "$f")" && cp -p "$REPO/$f" "$WT/$f" && copied+=("$f")
    done < <(git -C "$REPO" ls-files --others --ignored --exclude-standard -- "$patron")
  done < <(grep -vE '^\s*(#|$)' "$REPO/.worktreeinclude")
  [ ${#copied[@]} -gt 0 ] && COPIED="$(printf '%s\n' "${copied[@]}" | jq -R . | jq -s .)"
  log "copiado de .worktreeinclude: $(jq -r 'join(", ")' <<<"$COPIED")"
fi

STAGE="metadata"
hj herdr workspace report-metadata "$WT_WS" --source "$SOURCE" --token tarea="$TAREA"

STAGE="pane-repuesto"
# Si el pane de esta sesión es el único de su workspace, moverlo cerraría ese workspace (y si es el
# padre, dejaría huérfanos los worktrees del repo). Le dejamos una shell de repuesto.
MY_WS_PANES="$(jq -r --arg w "$MY_WS" '.result.workspaces[] | select(.workspace_id == $w) | .pane_count' <<<"$WSL")"
if [ "${MY_WS_PANES:-0}" -le 1 ]; then
  SPARE_CWD="$MY_CWD"; [ "$MY_WS" = "$PARENT" ] && SPARE_CWD="$REPO"
  log "dejando un pane de repuesto en $MY_WS"
  hj herdr tab create --workspace "$MY_WS" --cwd "$SPARE_CWD"
  SPARE="$(jq -r '.result.root_pane.pane_id' <<<"$OUT")"
fi

STAGE="mover-pane"
hj herdr pane move "$MY_PANE" --new-tab --workspace "$WT_WS" --focus
NEW_PANE="$(jq -r '.result.move_result.pane.pane_id' <<<"$OUT")"

STAGE="cerrar-raiz"
hj herdr pane close "$ROOT_PANE"

STAGE="hecho"
jq -n --arg ws "$WT_WS" --arg path "$WT" --arg branch "$BRANCH" --arg base "$BASE" \
      --arg pane "$NEW_PANE" --arg parent "$PARENT" --arg spare "$SPARE" --argjson copied "$COPIED" \
  '{ok:true, workspace_id:$ws, path:$path, branch:$branch, base:$base, pane_id:$pane,
    parent_workspace_id:$parent, copied:$copied, spare_tab:(if $spare == "" then null else $spare end)}'
