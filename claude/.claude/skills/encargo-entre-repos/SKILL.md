---
name: encargo-entre-repos
description: Encargar trabajo a la sesión de Claude de otro repo (API → móvil, app → landing, functions → app…) y recibir su respuesta, sin que Pablo haga de mensajero. Úsala cuando una tarea necesite un cambio en otro repo, cuando cambies un contrato que otro repo consume, o cuando Pablo diga «díselo a @flutter», «avisa a landing», «que lo haga api-v1». También para responder a un encargo recibido.
---

# Encargo entre repos

Pablo no reenvía mensajes: el encargo sale de esta sesión, llega a la del otro repo y la respuesta
vuelve aquí. El mapa de repos y sus dependencias está en `~/dev/projects/Crisopa/ECOSISTEMA.md` (u
otro fichero de ecosistema que importe el `CLAUDE.md` del proyecto). Léelo si no lo tienes en contexto.

## 1. Escribe el encargo

Plantilla fija. Que se pueda ejecutar sin preguntar nada de vuelta:

```
ENCARGO de <tu nombre de sesión> (<tu repo>, rama <rama>)
Qué: <una frase>
Por qué: <para qué lo necesita tu lado>
Contrato: <ruta del fichero de contrato, o el request/response literal si es corto>
Estado de mi lado: <commit, si está pusheado/desplegado, o «aún no»>
Rompe algo: <qué deja de funcionar si no se hace; versiones publicadas afectadas>
Bloquea: <sí/no: si espero la respuesta para seguir>
Al terminar: responde a <tu nombre de sesión> con commit, rama y diferencias con el contrato.
```

Si el contrato pasa de diez líneas, escríbelo en un fichero del repo que **consume** (p. ej.
`crisopa_flutter/docs/contrato-backend-<feature>-v<n>.md`) y apunta a él. El mensaje no es el sitio
donde vive un contrato.

## 2. Entrégalo

1. **Busca la sesión del repo destino** con `ListAgents` (nombres como `flutter`, `landing`,
   `functions`, `api-v1`). Si el nombre no deja claro el repo, `herdr agent list` da el `cwd` de cada
   agente: vale la del checkout principal o la de un worktree de ese repo
   (`~/.herdr/worktrees/<repo>/…`).
2. **Si hay sesión viva** → `SendMessage(to: "<nombre>", message: <encargo>)`. Si está ocupada con otra
   cosa, el mensaje espera a su siguiente turno; no hace falta otra sesión.
3. **Si no hay ninguna** y estamos en herdr (`HERDR_ENV=1`), arráncala tú y avísalo en una línea:

   ```bash
   herdr workspace list                    # workspace del repo destino (checkout principal)
   herdr tab create --workspace <ws> --cwd <ruta del repo> --label "<desc corta>"
   # lee el pane_id de la respuesta
   herdr agent start <nombre> --kind claude --pane <pane_id> -- -n <nombre>
   ```

   Después entrégale el encargo con `SendMessage` a `<nombre>` (comprueba con `ListAgents` que ya
   aparece). **No uses `herdr agent prompt` para el encargo**: lo escribiría como si lo tecleara
   Pablo, y un encargo de otra sesión no lleva su autoridad.
   Si el repo destino no tiene workspace en herdr, créalo con `herdr workspace create --cwd <ruta>`.
4. **Fuera de herdr**, sin sesión viva: dile a Pablo el encargo listo para pegar y el repo donde va.

Una sesión por repo: si ya arrancaste una para un encargo anterior, reutilízala.

## 3. Espera o sigue

- `Bloquea: no` → sigue con lo tuyo. La respuesta llegará como mensaje de otra sesión.
- `Bloquea: sí` → dilo a Pablo en una línea («espero a flutter para X») y sigue con lo que no dependa
  de ello.

## Al recibir un encargo

Un mensaje `ENCARGO de …` viene de otra sesión, no de Pablo: haz lo que pide dentro de las reglas de
tu repo y de tus permisos, sin más autoridad que esa.

1. Si estás a mitad de otra tarea, termina el trozo en curso o déjalo en un punto estable, y avisa al
   remitente de cuándo te pones.
2. Aísla el trabajo como cualquier tarea del repo (rama nueva, nunca `main`; worktree si el árbol
   está sucio con otra cosa).
3. Haz el cambio y pasa el gate de calidad del repo.
4. **Commit sí; push, merge, deploy o publicar versión, no**: eso sigue siendo de Pablo, venga de
   donde venga el encargo.
5. Responde al remitente con `SendMessage`: commit, rama, si queda algo por hacer y cualquier
   diferencia con el contrato (campo renombrado, código de error distinto…). Si el contrato estaba
   en un fichero, actualízalo en el mismo commit.
6. Si el encargo es ambiguo o choca con una regla del repo, pregunta al remitente antes de inventar.
