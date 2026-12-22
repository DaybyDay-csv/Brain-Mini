<p align="center">
  <img src="docs/logo.png" width="128" alt="Logo de Brain Mini">
</p>

<h1 align="center">Brain Mini</h1>
<p align="center"><strong>IA local en macOS con un comando</strong></p>

<p align="center">
  <img src="docs/screenshots/widget-principal.png" width="320" alt="Widget principal de Brain Mini">
</p>

Instalador todo-en-uno para ejecutar y controlar **IA local en un Mac** desde un widget nativo de barra de menús:

- **Magnitude** (runtime de inferencia local + app de chat)
- **Brain Mini** (widget AppKit de barra de menús, modo IA Local / diario, cola local y panel)
- **Macs Fan Control** (curva de ventiladores por sensor CPU Core Average)
- **AlDente + HeatProtect** (límite de carga 70 % y protección térmica de batería)
- **Turbo Boost Switcher** (Intel: Turbo Boost desactivado en modo IA Local, activado en diario)
- **Qwen 3.5 4B** (modelo GGUF descargado con Magnitude, ~5,6 GB)

La app **Brain Mini** es un widget nativo (`NSStatusItem` + `NSPopover`) con estética macOS: tarjetas de estado (modo, RAM viva, worker, ventana), tarjeta de modo, cola de tareas local, detalle, nueva propuesta y accesos a Magnitude y panel local.

## Capturas del widget

Capturas de demostración con datos de ejemplo (el icono del cerebro aparece en la barra de menús, en la cabecera del widget y como icono de la app).

| Vista principal | Cola de tareas | En curso |
| --- | --- | --- |
| ![Widget principal: estado, RAM viva, modo y propuestas](docs/screenshots/widget-principal.png) | ![Cola de tareas locales](docs/screenshots/widget-cola.png) | ![Trabajo en ejecución y tareas interrumpidas](docs/screenshots/widget-en-curso.png) |

| Modo oscuro | Nueva propuesta | Modo IA Local activado |
| --- | --- | --- |
| ![Widget en modo oscuro](docs/screenshots/widget-oscuro.png) | ![Formulario de nueva propuesta](docs/screenshots/widget-nueva-propuesta.png) | ![Confirmación de modo IA Local con carga, temperatura, ventiladores y Turbo](docs/screenshots/widget-modo-ia-local.png) |

- **Principal**: modo, RAM disponible real (`vm_stat` + `memory_pressure`), worker local, ventana nocturna y propuestas pendientes con acciones (Ahora, Cola, Noche, Descartar).
- **Cola / En curso**: tareas programadas, trabajo activo, pausa/reanudación y recuperación de tareas interrumpidas.
- **Modo IA Local**: aplica límite de carga 70 %, protección térmica 30 °C, curva de ventiladores 55→85 °C por CPU Core (average) y Turbo Boost desactivado; el botón cambia a “Volver a modo diario”.
- **Detalle**: vista de una propuesta con conversación y decisiones ([captura](docs/screenshots/widget-detalle.png)).

## Instalación en un comando

Requisitos: **macOS 15 o superior** (requisito de Magnitude), cuenta de administrador, conexión a Internet y ~8 GB libres para el modelo. Recomendado **32 GB de RAM**; en equipos de 16 GB el umbral de admisión se ajusta automáticamente (experimental).

```bash
curl -fsSL https://raw.githubusercontent.com/DaybyDay-csv/Brain-Mini/main/install.sh | bash
```

También puedes clonar el repo y ejecutar `bash install.sh`.

El instalador:

1. Pide la contraseña de administrador **una sola vez** y la reutiliza para instalar lo que lo necesite.
2. Detecta qué apps ya tienes en `/Applications`, `~/Applications` o LaunchServices y **no las duplica**.
3. Instala desde fuentes oficiales lo que falte:
   - Magnitude: instalador oficial (`https://magnitude.dev/install.sh --desktop`)
   - Macs Fan Control 1.5.23 (zip oficial con checksum)
   - AlDente 1.40.3 (DMG oficial con checksum)
   - Turbo Boost Switcher 2.13.0 (DMG oficial con checksum; solo Intel)
   - Preinstala los helpers privilegiados de AlDente y Macs Fan Control cuando están incluidos en sus apps.
4. Instala HeatProtect (script + barra de menús universal) y sus LaunchAgents.
5. Copia el runtime autónomo de Brain Mini en `~/Library/Application Support/BrainMini/runtime` (sin Gen10, sin SSH, sin cuentas) y la app en `~/Applications/Brain Mini.app`.
6. Instala el CLI `brain-mini` en `~/bin/brain-mini` (y lo enlaza en `/usr/local/bin/brain-mini`).
7. Descarga el modelo **Qwen 3.5 4B** con Magnitude y guarda su ID en la configuración.

Opciones útiles:

```bash
bash install.sh --dry-run          # muestra lo que haría sin tocar nada
bash install.sh --skip-model       # no descarga el modelo
bash install.sh --skip-deps        # no instala apps de terceros
bash install.sh --force-app        # reinstala Brain Mini.app aunque exista
bash install.sh --models-dir RUTA  # directorio de modelos de Magnitude (si hay que configurarlo)
```

## Permisos (solo la primera vez)

El instalador abre al final el asistente de permisos de Brain Mini (`brain-mini permissions`):

- **Accesibilidad**: Ajustes del Sistema → Privacidad y seguridad → Accesibilidad → activar **Brain Mini**.
- **Automatización**: aceptar el aviso de que Brain Mini puede controlar **System Events** (se usa solo para activar/desactivar Turbo Boost).
- Si AlDente, Macs Fan Control o Turbo Boost Switcher muestran un aviso de helper/kext o contraseña de administrador, acéptalo una vez.
- Magnitude puede pedir completar su bienvenida la primera vez.

## Uso

- **Widget**: icono del cerebro en la barra de menús. Botón de modo:
  - **Poner en modo IA Local**: carga 70 %, batería 30 °C (reanuda 28 °C), ventiladores 55→85 °C y Turbo Boost desactivado.
  - **Volver a modo diario**: carga 70 %, batería 35 °C (reanuda 33 °C), ventiladores 55→90 °C y Turbo Boost activado.
- **✨ en el pie del widget**: abre **Magnitude** para chatear con la IA local.
- **Nueva propuesta** en el widget: crear una tarea local; puedes adjuntar un plan Markdown (`.md`, `.markdown` o `.txt`, hasta 32 KB) con vista previa, elegir destino (solo registrar, ahora, cola, esta noche, chat o descartar) y enviarla. Al aprobarla, el worker local la ejecuta contra Magnitude (loopback `127.0.0.1:10100`) y deja el resultado en el detalle; en **En curso** puedes **Aceptar** o **Rechazar** el resultado y **Reintentar** una tarea interrumpida.
- **Panel**: dashboard local en `http://127.0.0.1:17654`.
- **CLI**:

```bash
brain-mini status
brain-mini mode local-ai
brain-mini mode daily
brain-mini ask "Resume en una frase qué es Brain Mini"
brain-mini doctor
brain-mini permissions
```

## Cómo funciona

- **Sin Gen10 ni SSH**: el runtime del pack usa SQLite local en `~/Library/Application Support/BrainMini/state/state.sqlite3` y un worker LaunchAgent (`com.daybyday.brain-mini-worker`) que ejecuta tareas aprobadas contra Magnitude por loopback.
- **RAM real**: el trackeo usa `vm_stat` + `memory_pressure` (margen vivo de macOS), no el snapshot cacheado de Magnitude. La tarjeta muestra el margen estimado y su desglose en tooltip.
- **Ventiladores**: Macs Fan Control guarda el preset `Unsaved` en `com.crystalidea.macsfancontrol` (`ActivePreset`) con el sensor **CPU Core (average)**.
- **Batería/carga**: HeatProtect escribe `~/.config/heatprotect.conf` y pausa/reanuda la carga vía AlDente. En macOS reciente se activa `allowChargeLimitsBelow80`.
- **Turbo Boost**: en Intel, el script activa/desactiva Turbo Boost Switcher mediante System Events; en Apple Silicon se omite (no aplica).

## Estructura del repositorio

```
install.sh                 bootstrap de un comando
installer/install.sh       lógica de instalación idempotente
uninstall.sh               desinstalador de las piezas del pack
pack/runtime/              backend local (SQLite, worker, memoria, modo IA, dashboard)
pack/mac-menu/             BrainMini.m + binario universal precompilado
pack/mac-menu/assets/      logo e icono de app (AppIcon.icns, Logo, menú)
pack/heatprotect/          heat-protect.sh + HeatProtectBar universal
pack/bin/brain-mini        CLI instalado en ~/bin/brain-mini
docs/                      logo y capturas del widget
```

## Notas y límites

- Verificado en un MacBook Pro Intel (`MacBookPro16,1`) con macOS 26: runtime local, widget, modo IA Local/diario, ventiladores, batería, Turbo Boost, worker y flujo del instalador (dry-run, HOME aislado y descargas oficiales comprobadas por SHA-256). En **Apple Silicon** se instala el mismo stack, se omite Turbo Boost Switcher y el sensor de ventilador puede requerir ajuste manual en `local_ai_mode.json`; no se ha podido probar en hardware Apple Silicon en este repo.
- El modelo por defecto es Qwen 3.5 4B (cuantización recomendada por Magnitude para tu Mac). Para liberar RAM antes de cargarlo, cierra apps o usa el botón de modo IA Local; el worker no fuerza cierre de apps.
- No redistribuye binarios de terceros: descarga Magnitude, Macs Fan Control, AlDente y Turbo Boost Switcher desde sus fuentes oficiales. Cada app mantiene su propia licencia.
- Desinstalar el pack (deja las apps de terceros instaladas): `bash "$HOME/Library/Application Support/BrainMini/uninstall.sh"`.
- Licencia del código propio: MIT (ver `LICENSE`). HeatProtect es MIT de DayByDay Consulting.
