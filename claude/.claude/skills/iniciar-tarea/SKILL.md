---
name: iniciar-tarea
argument-hint: "[feat|fix|refactor|docs|worktree] qué vas a hacer — sin modo, lo propongo yo"
description: Iniciar una tarea en cualquier repo eligiendo su aislamiento (rama nueva o worktree) antes de tocar código. En herdr, el worktree se abre como workspace propio y esta sesión se muda ahí con su contexto. Úsala al empezar trabajo nuevo cuando quieras decidir tú rama vs worktree.
trigger: /iniciar-tarea
---

# /iniciar-tarea

Arranca una tarea dejando el aislamiento (rama o worktree) listo antes de tocar código. El modo es el
primer argumento; tú tienes el control.

## Uso

```
/iniciar-tarea feat <desc>               # rama nueva feat/<slug> (alias: fix, refactor, docs)
/iniciar-tarea worktree <desc>           # worktree aislado; ESTA sesión se muda (conserva contexto)
/iniciar-tarea <desc>                    # sin modo → propongo el modo según contexto
```

## Antes de nada: ¿dónde estamos?

```bash
git branch --show-current
git rev-parse --show-toplevel
git rev-parse --path-format=absolute --git-common-dir   # si no es <toplevel>/.git, estás en un worktree
```

Si **no** estás en `main` (o la rama por defecto) del checkout principal, **no crees rama ni
worktree a partir de ahí sin preguntar**. Ramificar desde una rama de trabajo deja un árbol anidado
difícil de desenredar. Ofrece las dos salidas y que el usuario elija:

- **volver a `main`** (antes o después de integrar lo actual) y partir de ahí, o
- **seguir en la rama actual**, sin crear nada.

## Modos

- **feat** (o `fix` / `refactor` / `docs`) → `git switch -c <tipo>/<slug>` con un `slug` kebab-case
  corto derivado de la descripción. **Nunca se commitea a `main`.**
- **worktree** → trabajo aislado en su propio directorio. Es **disruptivo** (cambia de contexto):
  **propón y confirma con el usuario** antes de crearlo. Ver "Worktree" abajo.
- **sin modo** → mira el contexto y **propón** el modo (y el tipo de rama), dejando elegir.

## Cuándo proponer worktree

- Working tree sucio + tarea nueva **no relacionada** con lo que ya hay sin commitear.
- El usuario dice "en paralelo", "mientras tanto", "sin tocar lo de ahora".
- Sesión larga o trabajo en background (típicamente delegado a un subagente).

## Worktree

Comprueba primero si estamos dentro de herdr (`HERDR_ENV` no basta: la app gráfica no lo define):

```bash
bash ~/.claude/skills/herdr-worktree/scripts/modo.sh   # app | tui | ninguno
```

### A) Dentro de herdr: `app` o `tui` (vía preferida)

El worktree se abre en su **propio space**, anidado bajo el del repo en la barra lateral. **Esta
sesión se muda ahí con todo su contexto**; no se arranca un agente nuevo.

Compón el skill global **`herdr-worktree`**, que lleva toda la mecánica (crear el checkout,
`.worktreeinclude`, mudar la sesión, retirar al cerrar) y tiene una sección para cada herdr. Pásale:

- **rama**: `<tipo>/<slug>` según el modo.
- **base**: `origin/<rama por defecto>` (normalmente `origin/main`), no `HEAD`.
- **etiqueta**: la desc corta. En la TUI, además `--source iniciar-tarea`.

Si el `CLAUDE.md` del proyecto dice algo sobre worktrees (qué trae `.worktreeinclude`, a qué BD
apunta el `.env`, hooks que deben viajar), tenlo en cuenta y dilo al confirmar.

### B) Fuera de herdr: `ninguno` (respaldo)

Aislamiento nativo de Claude Code:

- `EnterWorktree` para mover esta sesión, o
- `Agent` con `isolation: "worktree"` para delegarlo a un subagente.

Esta vía sigue siendo la de los **subagentes** aunque estemos en herdr. Son worktrees efímeros bajo
`.claude/worktrees/`, a otro nivel que los de herdr, y no se pisan.

## Pasos

1. **Localiza contexto**: si el repo tiene `graphify-out/`, úsalo primero; si la feature es amplia,
   `Explore` en paralelo. Solo después, lecturas concretas.
2. **Resuelve el aislamiento** según el modo (rama o worktree, confirmando worktree).
3. **Diseño (solo tareas complejas)**: si la interfaz no es obvia y el proyecto tiene un skill de
   diseño (p. ej. `codebase-design`), compónlo antes de implementar.
4. **TDD (opcional)**: si se pasa el flag `tdd` o el usuario lo pide, y el proyecto tiene skill
   `tdd`, compónlo. No es por defecto.
5. **Confirma en una línea** dónde quedamos (rama, o workspace y rama del worktree) y arranca a
   iterar.

## Después

Iterar según la política del `CLAUDE.md` del proyecto (commits, calidad durante la iteración). Para
cerrar, usa el skill `cerrar-tarea`.
