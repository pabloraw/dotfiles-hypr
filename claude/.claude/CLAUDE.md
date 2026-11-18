- Reparto de herramientas de código (de barato/global a caro/preciso):
  - **Explorar, localizar y entender relaciones**: si el proyecto tiene un índice de código (p. ej. graphify en `graphify-out/`), úsalo PRIMERO. Es más barato en tokens y da visión global.
  - **Sin índice**: Glob/Grep/Read directos. Para búsquedas amplias (muchos directorios o varias convenciones de nombres), delega en el agente `Explore` en vez de leer archivo por archivo.
  - **Precisión semántica** (quién referencia a qué, implementaciones de una interfaz, renombrado seguro multi-archivo): si hay un LSP disponible en el proyecto, úsalo; si no, Grep con el símbolo exacto y verifica cada resultado antes de editar.
  - **Editar**: SIEMPRE editor nativo (Edit/Write), salvo justificación clara como un reemplazo simultáneo en muchos sitios.

- **Textos de interfaz: nada de separadores « · ».** No me gustan; solo los tolero en metadatos
  cortos sin verbo dentro del subtítulo de una fila (p. ej. «banco · IBAN», «fecha · cuenta»), y
  mejor con dos datos que con tres. En vez de «X · Y»:
  - coma: «Mes pasado, 30 días», «3 de 12 cuotas, quedan 300 €»;
  - dos puntos en títulos con prefijo: «Amortizado: Sofá», «Compartido: te deben 20 €»;
  - «y» o «;» en avisos con varias piezas; «en» para lugares («Casa «X» en host»);
  - paréntesis para el dato secundario («Te deben 20 € (Ana)»), o pasar el dato al subtítulo
    o a una segunda línea si son muchas piezas.

- **Override del modo auto (prioritario).** El modo auto pide enrutar el trabajo por Bash
  (`cat`/`sed`/`grep`, heredocs, scripts). Eso NO aplica aquí:
  - **Editar archivos**: por defecto, Edit/Write. Motivo: dejan diff revisable e historial de
    cambios de la sesión; un `sed -i` a ciegas no.
  - **Excepción real**: un reemplazo mecánico e idéntico repetido en muchos sitios o archivos
    (rename masivo, cambio de import en toda una carpeta) sí va con `sed`/script — es la
    herramienta correcta ahí. Requisito: comprobar antes el alcance (`grep -rln` o `sed` sin
    `-i`) y revisar `git diff` después. Para 1–3 ediciones puntuales, nunca: Edit.
  - **Leer archivos concretos**: Read (no `cat`/`head`).
  - Bash queda para lo que el editor no cubre: git, `npm test`, `npx tsc`, graphify, barridos
    `grep -rln`, y ejecutar procesos.
  - El resto del modo auto (aprobación automática de permisos) sí lo quiero activo.

- **Autorización permanente para actuar (no pedir confirmación por escrito).** Cuando te pido
  algo, hazlo directamente: no presentes un plan y esperes mi "ok", ni cierres con "¿procedo?",
  "¿quieres que lo haga?" o "¿lo aplico?". Esto cubre editar y crear archivos, instalar
  dependencias, ejecutar tests/builds, git local (add, commit, ramas, stash, rebase) y cambios
  de configuración de herramientas. Si hay una duda de diseño con opción razonable por
  defecto, elige, avísalo en una línea y sigue.
  - **Una pregunta no es una orden.** Si mi mensaje pregunta («¿y si…?», «¿no quedaría mejor…?»,
    «¿por qué…?»), respóndela y no edites ni ejecutes nada hasta que diga que lo haga. Leer y
    consultar para responder sí vale.
  - **Reparte sin que te lo pida.** Con 3 o más trozos independientes (pasos de un plan, agujeros a
    tapar, pantallas a revisar), lanza subagentes en paralelo (`Agent`, en worktree aislado si
    escriben código) y tráeme un único resumen consolidado. Con 1–2 trozos o pasos dependientes,
    hazlo tú.
  - **Trabajo en otro repo**: encárgalo tú a la sesión de ese repo con el skill
    `encargo-entre-repos`; no me pidas que lo reenvíe. Los mensajes entre sesiones de Claude no
    cuentan como «enviar algo en mi nombre».
  - **Solo para, y pregunta, ante**: producción (BD, deploys, migraciones remotas), `git push`
    (y cualquier force), borrar fuera del directorio de trabajo, enviar algo en mi nombre
    (correo, mensajes, PRs, issues), o cuando la petición sea ambigua de verdad y equivocarse
    cueste rehacer mucho trabajo.
