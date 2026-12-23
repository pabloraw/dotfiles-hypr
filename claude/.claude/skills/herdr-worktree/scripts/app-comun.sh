# Funciones compartidas por app-abrir.sh y app-retirar.sh. Se carga con `source`, no se ejecuta.
#
# En herdr-app las terminales viven en herdr-core (`hc`) y su sitio son dos etiquetas: herdr.space y
# herdr.tab. Cambiarlas no mueve una terminal que ya tiene pane: antes hay que soltarla con
# `terminal.park`, que le quita el pane sin cerrar el proceso. Un herdr.tab desconocido crea tab.

STAGE="inicio"
ME="${HC_TERMINAL_ID:-}"
OUT=""

log() { printf '· %s\n' "$*" >&2; }

# Ejecuta un comando y deja su salida en $OUT. Sin subshell: si falla, `fail` corta el script.
ej() { OUT="$("$@" 2>&1)" || fail "$* -> $OUT"; }

# Spaces de este equipo, como array JSON, en $SPACES.
SPACES="[]"
leer_spaces() {
  SPACES="$(herdr-app ls 2>/dev/null | jq -c '[(if type == "array" then . else .spaces end)[] | select(.machine == null)]')" \
    && [ -n "$SPACES" ] || fail "herdr-app ls no responde"
}
space_de() { jq -r --arg t "$1" '[.[] | select(any(.tabs[].terminals[]; .terminal == $t)) | .id][0] // empty' <<<"$SPACES"; }
existe_space() { jq -e --arg s "$1" 'any(.[]; .id == $s)' <<<"$SPACES" >/dev/null; }
terminales_de() { jq -r --arg s "$1" '.[] | select(.id == $s) | .tabs[].terminals[].terminal' <<<"$SPACES"; }
# Terminales con un agente dentro (las shells no tienen status), menos la de esta sesión.
agentes_de() { jq -r --arg s "$1" --arg me "$ME" '.[] | select(.id == $s) | .tabs[].terminals[] | select(.status != null and .terminal != $me) | .terminal' <<<"$SPACES"; }
carpeta_viva() { hc get "$1" --json 2>/dev/null | jq -r '.foreground.cwd // .cwd // empty'; }

# Space cuyo checkout es $1: por su carpeta o, si no, por dónde está ahora alguna de sus terminales
# (la carpeta de un space es la de su nacimiento, a menudo ~).
space_en() {
  local ruta="$1" s t c
  s="$(jq -r --arg r "$ruta" '[.[] | select(.folder == $r) | .id][0] // empty' <<<"$SPACES")"
  if [ -z "$s" ]; then
    while IFS= read -r t; do
      [ -n "$t" ] && [ "$t" != "$ME" ] || continue
      c="$(carpeta_viva "$t")"
      [ -n "$c" ] && [ "$(git -C "$c" rev-parse --show-toplevel 2>/dev/null)" = "$ruta" ] || continue
      s="$(space_de "$t")"; break
    done < <(jq -r '.[].tabs[].terminals[].terminal' <<<"$SPACES")
  fi
  printf '%s' "$s"
}

# Espera a que la terminal $1 esté en el space $2 ("" = en ninguno). Hasta 10 s.
esperar_en() {
  local _
  for _ in $(seq 40); do
    leer_spaces
    [ "$(space_de "$1")" = "$2" ] && return 0
    sleep 0.25
  done
  return 1
}

# Muda la terminal de esta sesión, viva, al space $1. Si no llega, la devuelve a donde estaba: una
# terminal soltada y sin space sigue corriendo, pero no se ve.
mudarme_a() {
  local destino="$1" origen
  leer_spaces
  origen="$(space_de "$ME")"
  [ "$origen" = "$destino" ] && return 0
  existe_space "$destino" || fail "no existe el space $destino"
  ej herdr-app do terminal.park "$(jq -nc --arg t "$ME" '{terminal:$t}')"
  esperar_en "$ME" "" || fail "la terminal $ME no se soltó de su space"
  if ! hc label "$ME" "herdr.space=$destino" "herdr.tab=$(nuevo_tab)" >/dev/null 2>&1 || ! esperar_en "$ME" "$destino"; then
    hc label "$ME" "herdr.space=$origen" "herdr.tab=$(nuevo_tab)" >/dev/null 2>&1
    fail "la terminal $ME no llegó a $destino; devuelta a $origen"
  fi
}
nuevo_tab() { printf 'tb%s' "$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"; }

# Un space sin terminales se cierra: si esta sesión es la única del space $1, deja una shell en $2.
SPARE=""
dejar_repuesto() {
  [ "$(terminales_de "$1" | wc -l)" -le 1 ] || return 0
  log "dejando una terminal de repuesto en el space de origen"
  ej herdr-app do tab.new "$(jq -nc --arg s "$1" --arg f "$2" '{space:$s, folder:$f, focus:false}')"
  SPARE="$(jq -r '.terminal // empty' <<<"$OUT")"
}

enfocarme() { herdr-app do pane.focus "$(jq -nc --arg t "$ME" '{terminal:$t}')" >/dev/null 2>&1 || log "no se pudo enfocar la sesión"; }

exigir_app() {
  command -v jq >/dev/null || { echo '{"ok":false,"stage":"inicio","error":"falta jq"}'; exit 1; }
  local modo; modo="$(bash "$(dirname "${BASH_SOURCE[0]}")/modo.sh")"
  [ "$modo" = app ] || fail "esta sesión no corre en herdr-app (modo: $modo)"
}
