#!/usr/bin/env bash
# Dice en qué herdr corre esta sesión. Imprime una sola palabra:
#
#   tui      la TUI `herdr` (HERDR_ENV=1)                 -> crear.sh / retirar.sh
#   app      la app gráfica `herdr-app` de este equipo    -> app-abrir.sh / app-retirar.sh
#   ninguno  ni una ni otra                               -> aislamiento nativo de Claude Code
#
# HERDR_ENV manda: si la TUI corre dentro de una terminal de la app, el pane es de la TUI.
# Tener HC_TERMINAL_ID no basta para `app`: una sesión en otra máquina también lo lleva, y ahí no
# hay ventana que manejar. Por eso se comprueba que la app abierta muestre esta terminal.

if [ "${HERDR_ENV:-}" = 1 ]; then echo tui; exit 0; fi

if [ -n "${HC_TERMINAL_ID:-}" ] && command -v herdr-app >/dev/null && command -v hc >/dev/null && command -v jq >/dev/null \
  && herdr-app ls 2>/dev/null | jq -e --arg t "$HC_TERMINAL_ID" \
       '[(if type == "array" then . else .spaces end)[] | select(.machine == null) | .tabs[].terminals[].terminal] | index($t) != null' >/dev/null 2>&1
then echo app; else echo ninguno; fi
