---
name: cerrar-tarea
argument-hint: sin argumentos — cierra la tarea de esta rama
description: Cerrar una tarea terminada en cualquier repo — gate de calidad según lo tocado y luego recomendar merge local o PR, integrando solo tras confirmación. Si la tarea vive en un worktree de herdr, retira además el checkout. Úsala cuando la tarea esté lista para integrar.
trigger: /cerrar-tarea
---

# /cerrar-tarea

Cierra una tarea **terminada** (lista para integrar, no solo aprobada): pasa el gate de calidad y
integra la rama, recomendando la vía pero **esperando confirmación** antes de tocar el remoto.

## Uso

```
/cerrar-tarea            # gate de calidad + recomendar vía de cierre
```

## Pasos

1. **Gate de calidad según lo tocado**:
   - Si el `CLAUDE.md` del proyecto tiene una sección **"Gate de calidad"**, sigue esa (manda sobre
     lo de abajo).
   - Si no, detecta el stack y aplica lo equivalente:
     - `package.json` → los scripts que existan de `lint`, typecheck (`npx tsc --noEmit` si hay
       `tsconfig.json`), `test` en modo una pasada y `build` si hay riesgo de romper compilación.
     - `pubspec.yaml` → `flutter analyze` y `flutter test` (o `dart analyze` / `dart test`).
     - Otros (`pyproject.toml`, `Cargo.toml`, `go.mod`…) → su linter y tests estándar.
   - Tests solo si se tocó zona con tests; build solo si hay riesgo. Lint y typecheck siempre.
   - Si algo falla, **arréglalo antes de seguir** y dilo. Puedes sugerir `/code-review` para una
     revisión más profunda del diff.
2. **Recomienda la vía de cierre** con un motivo de una línea:
   - **merge local a `main`** (`git switch main && git merge --no-ff <rama> && git push`) para cambio
     pequeño y de bajo riesgo;
   - **push + PR** (`git push -u origin <rama>` + `gh pr create`) para feature o algo delicado.
   - Si el repo no tiene remoto, solo merge local, sin push.
3. **Espera la confirmación del usuario** antes de `push` / `merge` / `gh pr create`. Son acciones de
   salida.
4. **Tras integrar**: vuelve a `main`, deja el árbol limpio y **borra la rama ya mergeada**
   (`git branch -d <rama>`), sin preguntar. Solo en la vía de **merge local**: en la de PR la rama
   sigue viva hasta que se mergee en GitHub. `-d` se niega a borrar una rama sin mergear, así que no
   hay riesgo de perder trabajo (nunca `-D`).
5. **Si la tarea vive en un worktree**, retira el checkout. Ver abajo.

## Retirar el worktree

Comprueba si estás en un worktree enlazado (el toplevel no coincide con el checkout principal):

```bash
git rev-parse --show-toplevel
git rev-parse --path-format=absolute --git-common-dir   # <principal>/.git
```

**Antes de salir del worktree, libera lo que el proyecto le asignó** (BD local, puerto, servidores):
si el `CLAUDE.md` del proyecto indica un paso para retirar un worktree (en Crisopa,
`./scripts/db-local.sh retirar`), ejecútalo desde dentro del worktree y para antes su servidor de
desarrollo si lo lanzaste tú. Fuera ya no se puede: el comando sabe qué liberar por la ruta desde
la que corre.

### En herdr

Lo es si `bash ~/.claude/skills/herdr-worktree/scripts/modo.sh` responde `app` o `tui`.

El paso 4 ya se ocupa de la rama; herdr solo retira el **checkout**. Compón el skill global
**`herdr-worktree`** (sección "Retirar" del herdr que toque). En resumen: `ExitWorktree` con `"keep"`
y luego su script (`app-retirar.sh` en la app, `retirar.sh` en la TUI), que devuelve la sesión al
space del repo y solo entonces quita el checkout — en ese orden, porque cerrar el space del worktree
mata la sesión que corra dentro.

Si la vía fue **PR**, no retires nada todavía: la rama sigue viva hasta que se mergee en GitHub. Dilo
y deja el worktree donde está.

### Fuera de herdr

Si la sesión entró con `EnterWorktree` **creando** el worktree (parámetro `name`, bajo
`.claude/worktrees/`), ahí sí puede retirarlo al salir:

```
ExitWorktree(action: "remove")   # trabajo integrado; borra directorio y rama
ExitWorktree(action: "keep")     # para volver luego
```

`remove` se **niega** si quedan cambios sin commitear o commits sin integrar, y lista lo que hay. No
reintentes con `discard_changes: true` por tu cuenta: enseña la lista y que decida el usuario.

## Notas

- Conventional commits según el `CLAUDE.md` del proyecto; por defecto en español y sin
  atribución/co-author.
- Nunca `push --force`, `reset --hard` ni otros destructivos. Si el proyecto tiene hooks de
  guardarraíles, respétalos: no los esquives.
- Dentro de un worktree, no toques el checkout principal. Si necesitas mirar algo de `main`, hazlo
  **después** de retirar el worktree, desde el principal.
