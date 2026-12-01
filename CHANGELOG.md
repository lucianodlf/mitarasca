# Changelog

Formato: [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/). Versionado: [SemVer](https://semver.org/spec/v2.0.0.html) en 0.y.z. Las versiones anteriores a 0.2.0 están como tags de git.

## [Unreleased]

## [0.4.0] - 2026-12-01

### Añadido
- `mitarasca backup [--motivo <texto>]`: copia consistente de la base en `paths.backups` (o `backups/` junto a la base), aunque la web esté abierta.
- `mitarasca init` hace un backup de la base antes de aplicar migraciones pendientes.

### Cambiado
- El instalador por `curl | bash` actualiza la instalación existente donde esté (sigue el symlink `~/.local/bin/mitarasca`) y frena si no es un clon git limpio, en vez de crear otra en `~/.local/share/mitarasca`. Al terminar muestra la versión anterior y la nueva y los procesos de mitarasca que hay que reiniciar.

## [0.3.0] - 2026-12-01

### Cambiado
- `mitarasca imagenes-nuevas` usa `paths.inbox` del config por defecto y, si el inbox no existe, avisa la ruta en vez de fallar con `ENOENT`.
- `mitarasca config path` indica si cada config existe, de dónde sale la DB (`DB_PATH`, config o fallback) y las rutas de `paths`.

### Corregido
- El instalador deja `bun` y `~/.local/bin` en el `PATH` del shell; `mitarasca uninstall` avisa de esa línea para borrarla a mano.

## [0.2.0] - 2026-11-03

### Añadido
- Instalación simple en Linux: `scripts/install.sh` (desde un clon o con `curl | bash`) deja el comando global `mitarasca`.
- Comandos `init`, `demo [--reseed]`, `mcp`, `web` (alias de `ui`) y `uninstall`.
- Modo demo con `--demo` o `MITARASCA_DEMO=1` para la CLI, la web, el MCP y Docker.
- Comandos `regla-invisible` y activar/desactivar reglas invisibles.
- Script de backfill de las etiquetas de deuda en los movimientos de cuota.
- Landing de producto y sitio de documentación.

### Cambiado
- Solo `mitarasca init` y `mitarasca demo` crean la base; el resto de los comandos, la API y el MCP avisan qué comando correr.
- Los errores de la CLI muestran solo el mensaje; `MITARASCA_DEBUG=1` muestra el stack completo.
- Docker ya no fija `DB_PATH`; crear antes la carpeta de datos con `mkdir -p data-docker`.
- Las cuotas heredan las etiquetas de la deuda al crear su movimiento.

[Unreleased]: https://github.com/lucianodlf/mitarasca/compare/v0.4.0...HEAD
[0.4.0]: https://github.com/lucianodlf/mitarasca/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/lucianodlf/mitarasca/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/lucianodlf/mitarasca/compare/v0.1.1...v0.2.0
