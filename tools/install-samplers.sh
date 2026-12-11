#!/bin/sh
# Install the solver binaries Sweetpea_Rhombus can use.
#
#   unigen          needed only by ~strategy: #'unigen
#   cryptominisat5  needed by #'iterate and #'uniform, and installed here only
#                   if you do not already have one
#
# Both come from SweetPea's own release of them:
# https://github.com/sweetpea-org/unigen-exe
#
# Usage:
#   sh tools/install-samplers.sh                     # into ~/.local
#   PREFIX=/usr/local sh tools/install-samplers.sh   # needs write access
#   UNIGEN_TAG=v0.2 sh tools/install-samplers.sh     # pin a different release
#
# Nothing here needs sudo unless you choose a PREFIX that does.
set -eu

TAG="${UNIGEN_TAG:-v0.2}"
PREFIX="${PREFIX:-$HOME/.local}"
LIBDIR="$PREFIX/lib/unigen-exe"
BINDIR="$PREFIX/bin"
BASE="https://github.com/sweetpea-org/unigen-exe/releases/download"

# ---------------------------------------------------------------- platform
SYS="$(uname -s)"
case "$SYS/$(uname -m)" in
  Darwin/arm64)                 ASSET=mac-apple-silicon ;;
  Darwin/x86_64)                ASSET=mac-intel ;;
  Linux/x86_64 | Linux/amd64)   ASSET=linux-x86_64 ;;
  *)
    echo "No released binary for $SYS/$(uname -m)." >&2
    echo "" >&2
    echo "That is not fatal: ~strategy: #'iterate and #'uniform need a SAT" >&2
    echo "solver, which your package manager has (apt install cryptominisat," >&2
    echo "brew install cryptominisat), and #'random needs no binary at all." >&2
    echo "Only #'unigen needs this download." >&2
    exit 1 ;;
esac

# ------------------------------------------------------------------- tools
if command -v curl >/dev/null 2>&1; then
  FETCH='curl -fsSL -o'
elif command -v wget >/dev/null 2>&1; then
  FETCH='wget -q -O'
else
  echo "Need curl or wget to download $BASE/$TAG/$ASSET.zip" >&2
  exit 1
fi
command -v unzip >/dev/null 2>&1 || { echo "Need unzip." >&2; exit 1; }

# ---------------------------------------------------------------- download
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM

echo "Downloading $ASSET.zip from release $TAG..."
# shellcheck disable=SC2086
$FETCH "$TMP/exe.zip" "$BASE/$TAG/$ASSET.zip"
unzip -q -o "$TMP/exe.zip" -d "$TMP"

[ -d "$TMP/$ASSET" ] || { echo "Archive did not contain $ASSET/" >&2; exit 1; }

# ----------------------------------------------------------------- install
# The whole folder, not just the executables: each binary loads its libraries
# through @executable_path, so unigen only runs with its .dylib/.so siblings
# beside it. That is why a bare `mv unigen /usr/local/bin` fails.
mkdir -p "$LIBDIR" "$BINDIR"
cp "$TMP/$ASSET/"* "$LIBDIR/"
chmod +x "$LIBDIR"/* 2>/dev/null || true

# macOS marks anything downloaded as quarantined, and refuses to load the
# libraries one at a time until each is cleared. Clear the folder in one go.
if [ "$SYS" = "Darwin" ] && command -v xattr >/dev/null 2>&1; then
  xattr -dr com.apple.quarantine "$LIBDIR" 2>/dev/null || true
fi

# A wrapper rather than a symlink, so @executable_path still resolves to the
# folder the libraries are in.
wrap() {
  printf '#!/bin/sh\nexec "%s/%s" "$@"\n' "$LIBDIR" "$1" > "$BINDIR/$1"
  chmod +x "$BINDIR/$1"
  echo "  $BINDIR/$1"
}

echo "Installed:"
wrap unigen

# Only if there is no solver already: a wrapper earlier on PATH than your
# package manager's would silently replace the solver the rest of the suite
# uses, which is not this script's business.
if command -v cryptominisat5 >/dev/null 2>&1; then
  echo "  (cryptominisat5 already on PATH at $(command -v cryptominisat5) --" \
       "left alone)"
else
  wrap cryptominisat5
fi

# cmsgen ships in the same archive and is deliberately not installed: it takes
# no sampling set, so it cannot be told to be uniform over sequences rather
# than over whole assignments. ~strategy: #'cmsgen says so and refuses.

# ------------------------------------------------------------------ verify
if "$BINDIR/unigen" --help >/dev/null 2>&1; then
  echo "unigen runs."
else
  echo "" >&2
  echo "unigen installed but would not run. On macOS this is usually" >&2
  echo "Gatekeeper refusing an unsigned binary: open it once from Finder," >&2
  echo "or run  spctl --add $LIBDIR/unigen" >&2
  exit 1
fi

case ":$PATH:" in
  *":$BINDIR:"*) ;;
  *)
    echo ""
    echo "NOTE: $BINDIR is not on your PATH. Add it:"
    echo "  echo 'export PATH=\"$BINDIR:\$PATH\"' >> ~/.zshrc && exec zsh" ;;
esac
