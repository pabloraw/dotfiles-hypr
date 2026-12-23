#!/usr/bin/env bash
# herdr-app: abre un worktree en su propio space y muda ahí esta sesión, en una sola llamada.
#
#   Crear:           app-abrir.sh --repo <checkout principal> --branch <rama> --label "<desc>" [--base <ref>]
#   Abrir existente: app-abrir.sh --repo <checkout principal> --branch <rama> --existente [--label "<desc>"]
#
# Crear exige que la rama no exista. `--existente` usa el worktree de esa rama o, si la rama existe
# sin worktree, se lo crea. Si su space ya está abierto con otro agente dentro, solo lo enseña: no
# mete una segunda sesión en el mismo checkout (`moved: false`).
#
# Después queda la llamada a herramienta `EnterWorktree(path)`, salvo con `moved: false`.
#
# Salida: progreso en stderr; en stdout un único JSON con {ok, moved, space_id, path, branch, base,
# terminal, origin_space_id, copied, spare_terminal}. Si falla: {ok:false, stage, error, state}.

set -uo pipefail

REPO="" BRANCH="" LABEL="" BASE="" EXISTENTE=0
WT="" SPACE="" ORIGEN="" COPIED="[]" ROOT_TAB=""
fail() {
  jq -n --arg stage "$STAGE" --arg error "$1" --arg s "$SPACE" --arg path "$WT" --arg t "$ME" --arg o "$ORIGEN" \
    '{ok:false, stage:$stage, error:$error, state:{space_id:$s, path:$path, terminal:$t, origin_space_id:$o}}'
  exit 1
}
source "$(dirname "${BASH_SOURCE[0]}")/app-comun.sh"

while [ $# -gt 0 ]; do
  case "$1" in
    --existente) EXISTENTE=1; shift; continue ;;
    --repo|--branch|--label|--base) [ $# -ge 2 ] || { echo "falta el valor de $1" >&2; exit 2; } ;;
    *) echo "argumento desconocido: $1" >&2; exit 2 ;;
  esac
  case "$1" in
    --repo) REPO="$2" ;; --branch) BRANCH="$2" ;; --label) LABEL="$2" ;; --base) BASE="$2" ;;
  esac
  shift 2
done

exigir_app
[ -n "$REPO" ] && [ -n "$BRANCH" ] || fail "uso: --repo y --branch son obligatorios"
[ -n "$LABEL" ] || { [ "$EXISTENTE" = 1 ] && LABEL="${BRANCH##*/}"; } || fail "uso: --label es obligatorio al crear"

STAGE="comprobar-repo"
REPO="$(cd "$REPO" 2>/dev/null && pwd -P)" || fail "no existe el repo"
COMMON="$(git -C "$REPO" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || fail "$REPO no es un repo git"
[ "$COMMON" = "$REPO/.git" ] || fail "$REPO no es el checkout principal (git-common-dir = $COMMON)"
HAY_RAMA=0; git -C "$REPO" show-ref --verify --quiet "refs/heads/$BRANCH" && HAY_RAMA=1
[ "$EXISTENTE" = 1 ] || [ "$HAY_RAMA" = 0 ] || fail "la rama $BRANCH ya existe; para abrirla usa --existente"
[ "$EXISTENTE" = 0 ] || [ "$HAY_RAMA" = 1 ] || fail "no existe la rama $BRANCH"

if [ "$EXISTENTE" = 1 ]; then
  WT="$(git -C "$REPO" worktree list --porcelain | awk -v b="branch refs/heads/$BRANCH" '/^worktree /{p=substr($0,10)} $0==b{print p}')"
  [ "$WT" != "$REPO" ] || { WT=""; fail "la rama $BRANCH está en el checkout principal, no en un worktree"; }
  [ -z "$WT" ] || [ -d "$WT" ] || fail "git registra $WT pero la carpeta no existe (git worktree prune la olvida)"
fi

STAGE="crear"
if [ -z "$WT" ]; then
  # El mismo sitio que usa el diálogo «New worktree» de la app: <directorio>/<repo>/<rama con guiones>.
  DIR="$(jq -r '.worktrees.directory // empty' "${HERDR_APP_HOME:-$HOME/.config/herdr-app}/settings.json" 2>/dev/null)"
  DIR="${DIR:-$HOME/.herdr/worktrees}"; DIR="${DIR/#\~/$HOME}"
  RUTA="$DIR/$(basename "$REPO")/${BRANCH//\//-}"
  [ ! -e "$RUTA" ] || fail "ya existe $RUTA"
  if [ "$EXISTENTE" = 1 ]; then
    log "creando el worktree de $BRANCH"
    ej git -C "$REPO" worktree add "$RUTA" "$BRANCH"
  else
    if [ -z "$BASE" ]; then
      BASE="$(git -C "$REPO" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
      [ -n "$BASE" ] || BASE="origin/main"
    fi
    case "$BASE" in
      origin/*) log "fetch de $BASE"; ej git -C "$REPO" fetch -q origin "${BASE#origin/}" ;;
    esac
    log "creando worktree $BRANCH desde $BASE"
    ej git -C "$REPO" worktree add --no-track -b "$BRANCH" "$RUTA" "$BASE"
  fi
  WT="$RUTA"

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
fi

salida() {
  jq -n --argjson moved "$1" --arg s "$SPACE" --arg path "$WT" --arg branch "$BRANCH" --arg base "$BASE" \
        --arg t "$ME" --arg o "$ORIGEN" --arg spare "$SPARE" --argjson copied "$COPIED" \
    'def nul: if . == "" then null else . end;
     {ok:true, moved:$moved, space_id:$s, path:$path, branch:$branch, base:($base|nul), terminal:$t,
      origin_space_id:$o, copied:$copied, spare_terminal:($spare|nul)}'
}

STAGE="space"
leer_spaces
ORIGEN="$(space_de "$ME")"
SPACE="$(space_en "$WT")"
if [ -n "$SPACE" ] && [ "$SPACE" != "$ORIGEN" ] && [ -n "$(agentes_de "$SPACE")" ]; then
  log "ese worktree ya está abierto con otro agente: lo enseño sin mudar esta sesión"
  ej herdr-app do space.select "$(jq -nc --arg s "$SPACE" '{id:$s}')"
  salida false; exit 0
fi
if [ -z "$SPACE" ]; then
  ej herdr-app do space.new "$(jq -nc --arg n "$LABEL" --arg f "$WT" '{name:$n, folder:$f, machine:"", focus:false}')"
  SPACE="$(jq -r '.space // empty' <<<"$OUT")"; ROOT_TAB="$(jq -r '.tab // empty' <<<"$OUT")"
  [ -n "$SPACE" ] && [ -n "$ROOT_TAB" ] || fail "respuesta inesperada de space.new: $OUT"
  for _ in $(seq 40); do leer_spaces; existe_space "$SPACE" && break; sleep 0.25; done
fi

STAGE="repuesto"
[ "$SPACE" = "$ORIGEN" ] || dejar_repuesto "$ORIGEN" "$REPO"

STAGE="mudar"
mudarme_a "$SPACE"
# Para que app-retirar.sh sepa a dónde volver.
[ "$SPACE" = "$ORIGEN" ] || hc label "$ME" "worktree.origen=$ORIGEN" >/dev/null 2>&1

STAGE="cerrar-raiz"
# La shell con la que nació el space ya no hace falta: esta sesión ocupa su sitio.
[ -z "$ROOT_TAB" ] || ej herdr-app do tab.close "$(jq -nc --arg t "$ROOT_TAB" '{id:$t, confirmed:true}')"
enfocarme

STAGE="hecho"
salida true
