#!/usr/bin/env bash
# Instalador de mitarasca para Linux. Dos formas:
#   ./scripts/install.sh                      (dentro de un clon: instala ese clon)
#   curl -fsSL https://raw.githubusercontent.com/lucianodlf/mitarasca/main/scripts/install.sh | bash
#                                             (clona en ~/.local/share/mitarasca)
# Actualizar: con curl | bash, detecta la instalación por el symlink ~/.local/bin/mitarasca
# y hace git pull en ese clon (si no es un clon limpio, frena y explica). Desde un clon,
# primero `git pull` y después ./scripts/install.sh. `mitarasca init` hace backup de la DB
# si hay migraciones pendientes. No usa sudo: si falta algo del sistema, muestra el comando.
# Variables: MITARASCA_DIR (dónde clonar), MITARASCA_REPO (URL a clonar), MITARASCA_YES=1
# (instala Bun sin preguntar).
set -euo pipefail
ORIG_PATH="$PATH" # el PATH de la terminal del usuario, antes de que el script lo toque

REPO_URL="${MITARASCA_REPO:-https://github.com/lucianodlf/mitarasca.git}"
BIN_DIR="$HOME/.local/bin"
LINK="$BIN_DIR/mitarasca"
ENTRY="packages/cli/src/index.ts"

say() { printf '%s\n' "$*"; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

# Comando sugerido para instalar paquetes del sistema según la distro.
pkg_hint() {
  if command -v apt-get >/dev/null 2>&1; then say "sudo apt-get install -y $*"
  elif command -v dnf >/dev/null 2>&1; then say "sudo dnf install -y $*"
  elif command -v pacman >/dev/null 2>&1; then say "sudo pacman -S --needed $*"
  else say "instalá con el gestor de paquetes de tu distro: $*"
  fi
}

need_pkg() {
  command -v "$1" >/dev/null 2>&1 && return 0
  say "Falta $1. Instalalo con:" >&2
  say "  $(pkg_hint "$1")" >&2
  exit 1
}

# Pregunta sí/no leyendo de /dev/tty (con curl | bash, stdin es el script).
confirm() {
  [ "${MITARASCA_YES:-}" = "1" ] && return 0
  local ans
  { exec 3</dev/tty; } 2>/dev/null || return 1
  printf '%s [s/N] ' "$1" >/dev/tty
  read -r ans <&3 || ans=""
  exec 3<&-
  [[ "$ans" =~ ^[sSyY] ]]
}

# "0.3.0 (abc1234)" a partir de un clon; vacío si no se puede leer.
version_of() {
  local dir="$1" v sha
  v="$(sed -n 's/^ *"version": *"\([^"]*\)".*/\1/p' "$dir/packages/cli/package.json" 2>/dev/null | head -1)"
  sha="$(git -C "$dir" rev-parse --short HEAD 2>/dev/null || true)"
  [ -n "$v" ] || [ -n "$sha" ] || return 0
  printf '%s%s' "${v:-?}" "${sha:+ ($sha)}"
}

# Carpeta de la instalación existente según el symlink, o vacío si no hay symlink.
# Frena si hay algo en esa ruta que no es un symlink a un clon de mitarasca.
existing_install() {
  local target
  if [ -L "$LINK" ]; then
    target="$(readlink -f "$LINK" 2>/dev/null || readlink "$LINK")"
    case "$target" in
      */"$ENTRY") ;;
      *) die "$LINK apunta a $target, que no es el CLI de mitarasca. Revisalo; si sobra, borralo (rm \"$LINK\") y volvé a correr el instalador." ;;
    esac
    [ -f "$target" ] \
      || die "$LINK apunta a $target, que ya no existe. Si moviste o borraste esa carpeta, borrá el symlink (rm \"$LINK\") y volvé a correr el instalador."
    printf '%s' "${target%/"$ENTRY"}"
  elif [ -e "$LINK" ]; then
    die "$LINK existe y no es un symlink del instalador. Movelo o borralo y volvé a correr el instalador."
  fi
}

# Frena si $1 no es un clon git limpio con rama remota: ahí un pull pisaría o fallaría.
check_clean_clone() {
  local dir="$1" changes
  [ "$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)" = "$dir" ] \
    || die "mitarasca está instalado en $dir, pero esa carpeta no es un clon git, así que no se puede actualizar con git pull. Si la instalaste a mano, actualizala igual que la instalaste; si no, corré mitarasca uninstall y volvé a correr el instalador."
  changes="$(git -C "$dir" status --porcelain --untracked-files=no)"
  if [ -n "$changes" ]; then
    say "Error: mitarasca está instalado en $dir y ese clon tiene cambios locales:" >&2
    say "$changes" | sed 's/^/  /' >&2
    say "Guardalos (git -C \"$dir\" stash) o descartalos, y volvé a correr el instalador." >&2
    exit 1
  fi
  git -C "$dir" rev-parse --abbrev-ref '@{upstream}' >/dev/null 2>&1 \
    || die "el clon $dir (rama $(git -C "$dir" rev-parse --abbrev-ref HEAD)) no sigue una rama remota. Actualizalo a mano: cd \"$dir\" && git pull && ./scripts/install.sh"
}

[ "$(uname -s)" = "Linux" ] || die "por ahora el instalador es solo para Linux."

# 1. ¿Clon local o curl | bash? En los dos, mirar si ya hay una instalación (symlink).
SCRIPT_PATH="${BASH_SOURCE[0]:-}"
FROM_CLONE=0
if [ -n "$SCRIPT_PATH" ] && [ -f "$SCRIPT_PATH" ] \
  && [ -f "$(dirname "$SCRIPT_PATH")/../$ENTRY" ]; then
  FROM_CLONE=1
fi
if [ "$FROM_CLONE" = "1" ]; then
  # Desde un clon, el symlink se rehace igual: uno roto o ajeno no frena.
  PREV_DIR="$(existing_install 2>/dev/null || true)"
else
  PREV_DIR="$(existing_install)"
fi
PREV_VERSION=""
[ -n "$PREV_DIR" ] && PREV_VERSION="$(version_of "$PREV_DIR")"
if [ "$FROM_CLONE" = "1" ]; then
  DIR="$(cd "$(dirname "$SCRIPT_PATH")/.." && pwd -P)"
  say "Instalando desde el clon: $DIR"
  if [ -n "$PREV_DIR" ] && [ "$PREV_DIR" != "$DIR" ]; then
    say "Aviso: $LINK apuntaba a otra instalación ($PREV_DIR); ahora va a apuntar a este clon."
    say "La otra carpeta y sus datos no se tocan."
  elif [ -n "$PREV_DIR" ]; then
    say "(este script no hace git pull: para traer la última versión, git pull antes de correrlo)"
  fi
elif [ -n "$PREV_DIR" ]; then
  # Update por curl | bash: actualizar el clon donde está instalado, esté donde esté.
  need_pkg git
  if [ -n "${MITARASCA_DIR:-}" ]; then
    WANT="$(realpath -m "$MITARASCA_DIR")"
    [ "$WANT" = "$PREV_DIR" ] \
      || die "mitarasca ya está instalado en $PREV_DIR, pero MITARASCA_DIR=$MITARASCA_DIR. Para actualizar la instalación existente, corré sin MITARASCA_DIR; para mudarla, corré mitarasca uninstall primero."
  fi
  check_clean_clone "$PREV_DIR"
  DIR="$PREV_DIR"
  say "Actualizando la instalación existente: $DIR"
  git -C "$DIR" pull --ff-only \
    || die "git pull falló en $DIR (¿cambios locales commiteados o historia distinta a la remota?). Revisalo con: git -C \"$DIR\" status"
else
  need_pkg git
  DIR="${MITARASCA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mitarasca}"
  if [ -d "$DIR/.git" ]; then
    say "Actualizando $DIR"
    git -C "$DIR" pull --ff-only
  elif [ -e "$DIR" ] && [ -n "$(ls -A "$DIR" 2>/dev/null)" ]; then
    die "$DIR existe y no es un clon de mitarasca. Movelo o usá MITARASCA_DIR=<otra ruta>."
  else
    say "Clonando $REPO_URL en $DIR"
    mkdir -p "$(dirname "$DIR")"
    git clone --depth 1 "$REPO_URL" "$DIR"
  fi
fi

# 2. Bun
if ! command -v bun >/dev/null 2>&1 && [ -x "$HOME/.bun/bin/bun" ]; then
  export PATH="$HOME/.bun/bin:$PATH"
fi
if ! command -v bun >/dev/null 2>&1; then
  say "Falta Bun (https://bun.sh), el runtime de mitarasca."
  if confirm "¿Lo instalo ahora con el instalador oficial (curl -fsSL https://bun.sh/install | bash)?"; then
    need_pkg curl
    need_pkg unzip
    curl -fsSL https://bun.sh/install | bash
    export PATH="$HOME/.bun/bin:$PATH"
  else
    say "Instalalo con: curl -fsSL https://bun.sh/install | bash" >&2
    say "y volvé a correr este script." >&2
    exit 1
  fi
fi
say "Bun $(bun --version)"

# 3. Dependencias, build de la web y DB por defecto
cd "$DIR"
bun install --frozen-lockfile
bun run --cwd packages/web build
# Desde $HOME: resuelve la DB igual que cuando el usuario corra `mitarasca` después.
(cd "$HOME" && bun "$DIR/packages/cli/src/index.ts" init)

# 4. Comando global
mkdir -p "$BIN_DIR"
chmod +x "$DIR/$ENTRY"
ln -sf "$DIR/$ENTRY" "$LINK"
say ""
say "Listo: $LINK -> $DIR/$ENTRY"
NEW_VERSION="$(version_of "$DIR")"
if [ -n "$PREV_DIR" ]; then
  if [ "$PREV_VERSION" = "$NEW_VERSION" ] && [ "$PREV_DIR" = "$DIR" ]; then
    say "Versión: $NEW_VERSION (sin cambios)"
  else
    say "Versión: ${PREV_VERSION:-desconocida} -> $NEW_VERSION"
  fi
  # Procesos de esta instalación (por el symlink o por la ruta del clon) que siguen con el
  # código viejo en memoria. Los de otras instalaciones no se listan.
  RUNNING=""
  if command -v pgrep >/dev/null 2>&1; then
    RUNNING="$(pgrep -af -- " (ui|web|serve|demo|mcp)( |\$)" 2>/dev/null \
      | grep -F -e "$LINK " -e "$DIR/$ENTRY " -e "$PREV_DIR/$ENTRY " || true)"
  fi
  if [ -n "$RUNNING" ]; then
    say ""
    say "Hay procesos de mitarasca corriendo con la versión anterior. Reinicialos:"
    say "$RUNNING" | sed 's/^/  /'
    say "(mitarasca web/serve: cortalo con Ctrl+C y volvé a lanzarlo; el MCP: reiniciá el cliente que lo usa)"
  else
    say "Si tenías mitarasca web o el MCP abiertos en otro lado, reinicialos para usar la versión nueva."
  fi
else
  say "Versión: $NEW_VERSION"
fi

# 5. PATH persistente: un script no puede cambiar el PATH de la terminal que lo lanzó,
# así que lo dejamos en el rc del shell (terminales nuevas) y avisamos cómo refrescar esta.
case "$(basename "${SHELL:-sh}")" in
  zsh) RC="$HOME/.zshrc" ;;
  bash) RC="$HOME/.bashrc" ;;
  *) RC="$HOME/.profile" ;;
esac
PATH_LINE='export PATH="$HOME/.bun/bin:$HOME/.local/bin:$PATH" # mitarasca'
if ! grep -qF '# mitarasca' "$RC" 2>/dev/null; then
  printf '\n%s\n' "$PATH_LINE" >> "$RC"
  say "Agregué el PATH (bun y $BIN_DIR) a $RC."
fi
NEED_REFRESH=1
if [[ ":$ORIG_PATH:" == *":$BIN_DIR:"* ]] && PATH="$ORIG_PATH" command -v bun >/dev/null 2>&1; then
  NEED_REFRESH=0
fi
if [ "$NEED_REFRESH" = "1" ]; then
  say "Para usar mitarasca en esta terminal ahora mismo, corré:"
  say "  . \"$RC\""
fi

say ""
say "Próximos pasos:"
say "  mitarasca demo      # abre la web con datos de ejemplo"
say "  mitarasca ui        # abre la web con tu base (vacía al principio)"
say "  mitarasca --help    # todos los comandos (agregá --demo para usar la demo)"
