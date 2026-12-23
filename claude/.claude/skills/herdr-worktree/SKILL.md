---
name: herdr-worktree
description: Mecánica de worktrees de git dentro de herdr, tanto la app gráfica (herdr-app) como la TUI — crear uno o abrir uno existente en su propio space anidado bajo el repo, mudar esta sesión ahí con su contexto, y retirarlo al terminar. Úsala cuando estemos dentro de herdr (HC_TERMINAL_ID o HERDR_ENV=1) y haya que crear, abrir, habitar o retirar un worktree («abre el worktree de X»), a menudo compuesta desde un skill de proyecto que ya decidió rama y base.
---

# Worktrees en herdr

Herdr abre cada worktree como **workspace propio**, anidado bajo el del repo en la barra lateral, con
su rama y su estado de git visibles. Esto es solo la mecánica: **rama, base y etiqueta las decide
quien invoca**, normalmente un skill de proyecto (convenciones de nombres, política de `main`, gate
de calidad). Esta skill no lee el `CLAUDE.md` del repo; lo que asuma del proyecto tiene que venir en
la invocación.

## Antes de nada

Hay dos herdr distintos y no comparten comandos. Pregunta en cuál corre esta sesión:

```bash
bash ~/.claude/skills/herdr-worktree/scripts/modo.sh
```

| Respuesta | Qué es | Qué usar |
|---|---|---|
| `app` | La app gráfica `herdr-app` | La sección **En herdr-app**, justo debajo. El resto de la skill no aplica. |
| `tui` | La TUI `herdr` (`HERDR_ENV=1`) | De **En la TUI** hasta el final. |
| `ninguno` | Fuera de herdr, o en una terminal de otra máquina | El aislamiento nativo de Claude Code (`EnterWorktree`, o `Agent` con `isolation: "worktree"`). |

Que `HERDR_ENV` esté vacío **no** significa que no estemos en herdr: la app no lo define.

## En herdr-app

Un worktree abierto es un **space** cuya carpeta es el checkout; la barra lo anida sola bajo el repo,
sin registrar ningún padre. Los scripts imprimen el progreso en stderr y un único JSON en stdout
(`ok: true` con los ids, u `ok: false` con `stage` y `error`).

### Crear o abrir, y mudarse

```bash
# Crear (la rama no existe todavía)
bash ~/.claude/skills/herdr-worktree/scripts/app-abrir.sh \
  --repo <checkout principal> --branch <rama> --base origin/main --label "<desc corta>"

# Abrir uno que ya existe (o una rama existente sin worktree)
bash ~/.claude/skills/herdr-worktree/scripts/app-abrir.sh \
  --repo <checkout principal> --branch <rama> --existente [--label "<desc corta>"]
```

`git worktree list` da el checkout principal (la primera línea) y las ramas con worktree.

El script crea el checkout si falta (y ahí copia lo gitignorado de `.worktreeinclude`), abre su space
o reutiliza el que haya, deja una terminal de repuesto si el space de origen se iba a quedar vacío,
**muda la terminal viva de esta sesión** y la enfoca. Mira `moved` en el JSON:

- **`moved: true`** → haz **una única llamada a herramienta**: `EnterWorktree(path: "<path del JSON>")`.
  Pide aprobación (ruta fuera de `.claude/worktrees/`): es lo esperado. Si el usuario la rechaza, la
  sesión queda en el space del worktree pero con el directorio del checkout principal: dilo y no
  edites nada hasta resolverlo.
- **`moved: false`** → ese worktree ya tiene otro agente dentro. El script solo ha enseñado su space:
  dilo y **no** llames a `EnterWorktree`, seríais dos sesiones escribiendo en el mismo checkout.

Lánzalo desde el checkout principal: `EnterWorktree` no salta de un worktree de herdr a otro. Di en el
resumen qué se copió (`copied`).

### Retirar

Primero, desde dentro: la limpieza del proyecto (p. ej. `./scripts/db-local.sh retirar`) y
`ExitWorktree(action: "keep")` (**nunca `"remove"`**). Y entonces:

```bash
bash ~/.claude/skills/herdr-worktree/scripts/app-retirar.sh --path <ruta del worktree>
```

Devuelve esta sesión al space del que salió (o al del repo; si no hay, lo crea), cierra el space del
worktree **con las shells que queden en él** y quita el checkout. Se niega, sin tocar nada, si el árbol
está sucio o si hay otro agente en ese space: díselo al usuario, no lo fuerces. Nunca borra la rama. Si
quedan restos, los lista en `leftovers`: dilo, no los borres tú.

La sesión se queda como tab del space del repo. Al terminar todo, **pregunta si la cierra o la
conserva**; si la cierra, escribe antes tu mensaje final y, como última llamada, usa
`herdr-app do tab.close '{"id":"<tab>","confirmed":true}'` con el tab que contiene tu
`$HC_TERMINAL_ID` en `herdr-app ls`. Cerrar el último tab de un space cierra el space.

### Si algo falla a medias

- `herdr-app ls` da los spaces, sus tabs y terminales. Tu terminal es `$HC_TERMINAL_ID`.
- Mudar una terminal son dos pasos, en este orden: `herdr-app do terminal.park '{"terminal":"<t>"}'` (la
  saca de su space sin cerrarla) y `hc label <t> herdr.space=<space> herdr.tab=<id nuevo>`. Solo con
  las etiquetas no se mueve.
- Una terminal soltada que no aparece en ningún space **sigue viva**: vuelve a etiquetarla. El script
  ya la devuelve a su sitio si no llega al destino.
- Cerrar un pane, tab o space **termina** lo que corra dentro. Un space sin terminales se cierra solo.

## En la TUI

Los comandos de herdr devuelven JSON. **Lee de la respuesta** el `workspace_id`, la ruta del checkout
y los ids de pane; no los adivines ni los deduzcas del orden de la barra lateral.

### Vía rápida: los scripts (úsala por defecto)

Toda la mecánica de herdr va en **una sola llamada** por sentido. Cada script imprime el progreso en
stderr y un único JSON en stdout (`ok: true` con los ids, u `ok: false` con `stage` y `error`).

### Crear y mudarse

```bash
bash ~/.claude/skills/herdr-worktree/scripts/crear.sh \
  --repo <ruta del checkout principal> \
  --branch <rama> --base origin/main \
  --label "<desc corta>" --source <skill que invoca>
```

Hace fetch de la base, asegura el workspace padre (lo registra si falta), crea el worktree, copia lo
gitignorado de `.worktreeinclude`, pone el metadato `$tarea`, deja un pane de repuesto si el
workspace de origen se iba a quedar vacío, **mueve ya el pane de esta sesión** al workspace nuevo y
cierra el pane raíz. Lo lanzas desde el checkout principal (`--repo` es esa ruta; dentro de un
worktree `git rev-parse --show-toplevel` no la da).

Después, **una única llamada a herramienta**: `EnterWorktree(path: "<path del JSON>")`. No queda
ningún paso de herdr detrás. `EnterWorktree` pide aprobación (ruta fuera de `.claude/worktrees/`):
es lo esperado. Si el usuario la rechaza, la sesión queda en el workspace del worktree pero con el
directorio del checkout principal: dilo y no edites nada hasta resolverlo.

Di en el resumen qué se copió (`copied`) y anota el `pane_id` del JSON: es el id literal que
necesitarás al cerrar.

### Retirar

Primero, desde dentro: la limpieza del proyecto (p. ej. `./scripts/db-local.sh retirar`) y
`ExitWorktree(action: "keep")`. Luego **mira `herdr workspace list`** por si cuelga del tuyo un
worktree de otra sesión (ver "Retirar el worktree" abajo). Y entonces:

```bash
bash ~/.claude/skills/herdr-worktree/scripts/retirar.sh --workspace <workspace del worktree>
```

Comprueba que el árbol está limpio (si no, para sin tocar nada), que el workspace es un worktree
enlazado y que el repo tiene un único padre; devuelve el pane de esta sesión al workspace del repo y
quita el checkout (con `git worktree remove` si el workspace ya se había cerrado). Nunca borra la
rama ni usa `--force`. Si quedan restos en la carpeta (`.next` de un servidor vivo, archivos de root
de Docker), los lista en `leftovers`: díselo al usuario, no los borres tú.

Si un script falla a medias, el JSON dice en qué `stage` y qué ids existen ya: continúa a mano con
las secciones de abajo desde ese punto.

## Referencia: los pasos a mano

Lo que hacen los scripts, paso a paso. Úsalo para retomar un fallo a medias o para casos raros.

## Crear el worktree

### 1. Asegura el workspace padre

Herdr agrupa los Spaces por `repo_key` (el `.git` del repo), y un worktree solo se anida si existe un
workspace registrado como **checkout principal** de ese repo. Un workspace creado con
`herdr workspace create --cwd <repo>` no lo está: no lleva metadatos de repo, así que el worktree
nacería como Space suelto.

```bash
herdr workspace list   # busca uno con worktree.repo_key del repo e is_linked_worktree: false
```

Si no hay ninguno, regístralo desde el workspace que ya tiene el checkout principal abierto — basta
con apuntar a cualquier worktree existente del repo, o al propio repo si aún no hay ninguno:

```bash
herdr worktree open --workspace <id-del-workspace-del-repo> --path <ruta> --no-focus
```

Responde `already_open: true` si esa ruta ya tenía workspace (no duplica nada) y de paso marca el
workspace de origen como padre. A partir de ahí los worktrees existentes se anidan solos.

Las acciones de worktree **arrancan siempre desde el workspace del repo principal**. Lanzadas desde
dentro de un worktree fallan con `linked_worktree_source`; si estás en uno, vuelve antes al workspace
padre.

### 2. Crea el worktree

```bash
REPO=<ruta del checkout principal>   # ojo: dentro de un worktree, git rev-parse --show-toplevel NO la da

herdr worktree create \
  --cwd "$REPO" \
  --branch <rama> --base <base> \
  --label "<desc corta>" --focus
```

`--base` explícito: herdr parte de `HEAD` por defecto, y casi siempre quieres salir limpio de la rama
por defecto del remoto (`origin/main`). Sin `--branch`, herdr decide el nombre; pásalo tú.

### 3. Etiqueta la fila

```bash
herdr workspace report-metadata <workspace-id> --source <skill> --token tarea="<desc corta>"
```

Es metadato de presentación: aparece en la barra lateral si la config lo pide
(`ui.sidebar.spaces.rows` con el token `$tarea`).

### 4. Lleva los archivos gitignorados

Un worktree es un checkout limpio: nace **sin** `.env`, `.env.local` ni nada ignorado, así que lo que
dependa de configuración no funcionará ahí. Los worktrees de Claude Code aplican `.worktreeinclude`
solos; **los de herdr no**. Si el repo tiene ese archivo (raíz, sintaxis de `.gitignore`):

```bash
WT=<ruta del checkout que devolvió worktree create>
if [ -f "$REPO/.worktreeinclude" ]; then
  grep -vE '^\s*(#|$)' "$REPO/.worktreeinclude" | while IFS= read -r patron; do
    # Solo lo gitignorado: lo versionado ya viene en el checkout.
    git -C "$REPO" ls-files --others --ignored --exclude-standard -- "$patron" | while IFS= read -r f; do
      mkdir -p "$WT/$(dirname "$f")"
      cp -p "$REPO/$f" "$WT/$f"
    done
  done
fi
```

Di en el resumen qué se copió. Si el `.env` copiado apunta a una BD real, en el worktree apunta
igual: eso lo resuelve el proyecto, no esta skill.

## Mudar esta sesión al worktree

Esta sesión se muda al worktree con todo su contexto, y el trabajo lo haces ahí mismo. No arranques
un agente nuevo en el pane raíz: nacería sin el contexto de esta conversación y sin el aislamiento
impuesto de Claude Code.

**Paso 1 — llamada a herramienta, no shell:**

```
EnterWorktree(path: "<ruta del checkout>")
```

Conserva el contexto y activa el aislamiento impuesto de Claude Code (bloqueos de escritura al
checkout principal). Pide aprobación por ser una ruta fuera de `.claude/worktrees/`: es lo esperado,
no un fallo.

> [!IMPORTANT]
> Solo funciona **desde el checkout principal**. Para saltar de un worktree a otro, `EnterWorktree`
> exige que el destino esté bajo `.claude/worktrees/`, y los de herdr no lo están.

**Paso 2 — deja un pane en el workspace padre antes de irte.**

> [!IMPORTANT]
> Si tu pane es el único del workspace padre, moverlo lo deja **sin panes y herdr lo cierra**. El
> repo se queda sin workspace padre: los worktrees existentes quedan huérfanos y el siguiente que
> crees se anida bajo cualquiera de ellos, no bajo el repo.

```bash
herdr workspace list   # mira pane_count del workspace padre
# si es 1, dale un pane de repuesto (queda como shell del repo, es útil):
herdr tab create --workspace <workspace-padre> --cwd <ruta del checkout principal>
```

**Paso 3 — mueve tu pane y cierra el raíz del worktree.**

```bash
herdr pane current --current      # lee de aquí el id literal de tu pane
herdr pane move <tu-pane-id> --new-tab --workspace <workspace-id> --focus
herdr pane close <pane-raiz-id>   # el que creó el worktree, ya vacío
```

**Escribe los ids literales, no `$HERDR_PANE_ID`.** Dentro de una sesión aislada en un worktree, la
guarda de worktree del repo rechaza los comandos que contienen variables resueltas en tiempo de
ejecución, porque no puede demostrar que no son git: *"runs herdr with a value computed at runtime
(the variable HERDR_PANE_ID) inside a construct too complex to verify"*.

El orden importa: mueve **antes** de cerrar, para que el workspace del worktree nunca se quede sin
panes. Tras `pane move` el pane recibe un id nuevo — léelo de `.result.move_result.pane.pane_id`.

Detalle menor: `EnterWorktree` cambia el directorio de Claude, no el de la shell del pane. Si luego
divides un pane, pasa `--cwd` explícito o heredarás el checkout principal.

## Retirar el worktree

> [!IMPORTANT]
> Retirar el workspace **cierra todos sus panes**, incluido aquel en el que corres. Sácate de ahí
> antes, o perderás la sesión a media frase.

Si quien invoca indicó un paso de limpieza del proyecto para el worktree (liberar su BD local o su
puerto, p. ej. `./scripts/db-local.sh retirar`), ejecútalo **ahora, desde dentro**: después ya no
se puede, porque el comando sabe qué liberar por la ruta desde la que corre.

**Mira antes qué cuelga del workspace que vas a retirar.** Herdr a veces anida el worktree de
**otra sesión** bajo el tuyo en vez de bajo el repo, y `worktree remove` cierra también sus panes
(ya pasó: se llevó una sesión de Claude a medias). Con `herdr workspace list`, si hay otros
worktrees del mismo repo creados después del tuyo, no retires a ciegas: avisa al usuario. Si ya
ocurrió, se recupera con `herdr worktree open --workspace <repo> --path <wt>` y
`herdr pane run <pane> "claude --resume <session-id>"` (la sesión está en
`~/.claude/projects/<ruta-del-worktree>/`).

Después devuelve la sesión al checkout principal y quita el aislamiento impuesto:

```
ExitWorktree(action: "keep")
```

**`"keep"` siempre, nunca `"remove"`.** `ExitWorktree` solo borra worktrees que creó ella misma; los
de herdr vienen de `git worktree add` y no los toca. Del checkout se encarga `worktree remove`, que
además respeta las confirmaciones de git.

```bash
# Devolver el pane al workspace del repo principal, ANTES de retirar nada.
# Id literal, leído de `herdr pane current --current`: con $HERDR_PANE_ID la guarda del repo refusa.
herdr pane move <tu-pane-id> --new-tab --workspace <workspace-del-repo> --focus

# Ahora el workspace del worktree ya no contiene tu sesión: retíralo.
herdr worktree remove --workspace <workspace-del-worktree>
```

Si tu pane era el único del workspace del worktree, moverlo lo cierra y `worktree remove` responde
`workspace_not_found`. Retira entonces el checkout con `git worktree remove <ruta>` desde el checkout
principal (sin `--force`: si se niega, hay trabajo sin integrar).

Si el workspace del repo ya no existe (murió al mudarte), créalo antes y regístralo como padre con
los pasos de "Asegura el workspace padre"; si no, no tienes a dónde volver.

`worktree remove` corre `git worktree remove` (nunca borra la rama) y pide `--force` si el árbol está
sucio. No pases `--force` por tu cuenta: si git se niega es porque hay trabajo sin integrar — dilo y
que decida el usuario. La rama la gestiona el skill de cierre del proyecto, no esta.

### Cerrar la sesión devuelta

El `pane move` de arriba deja tu sesión como **tab nueva** del workspace del repo, y ahí se queda.
Si no se cierra, cada tarea retirada suma un agente ocioso a ese Space y se acumulan sin límite.

Al terminar todo lo demás (integración, retirada, resumen), **pregunta al usuario si cierra esta
sesión o la conserva** (p. ej. porque sigue con algo en el repo). Si dice que la cierre:

1. Comprueba con `herdr workspace list` que el workspace del repo tiene **más de un pane**. Si el
   tuyo es el único, no lo cierres: vaciarlo cierra el workspace padre (ver el final de esta skill).
   Dilo y déjalo.
2. Escribe **antes** tu mensaje final: el cierre mata la sesión y lo que vaya después no llega.
3. Como **última** llamada del turno, con el id literal que devolvió el `pane move`
   (`.result.move_result.pane.pane_id`, o `pane_id` del JSON de `retirar.sh`):

```bash
herdr pane close <tu-pane-id>
```

## Errores que vas a ver

| Código | Qué significa |
|---|---|
| `linked_worktree_source` | Lanzaste `create`/`open` desde un worktree. Vuelve al workspace del repo principal. |
| `not_git_worktree` | El workspace de origen no está dentro de un repo (p. ej. `~`). Pasa `--workspace <id>` o `--cwd <repo>`. |
| `workspace_group_close_required` | Intentas cerrar el workspace del repo teniendo worktrees abiertos. No añadas `--group` para saltártelo: retira antes los worktrees. |

Si cierras el workspace del repo principal (o lo vacías de panes, que es lo mismo), herdr **asciende
a padre a otro workspace del repo** y le reescribe el `checkout_path` al checkout principal, aunque
lo que corra dentro sea un worktree. Síntoma: un worktree aparece anidado bajo otro worktree, y la
fila del falso padre enseña la rama equivocada. Se arregla creando un workspace en el repo y
registrándolo con el `worktree open` del paso 1; el workspace usurpado se queda con metadatos
mentirosos hasta que muevas su pane al workspace correcto o lo cierres.
