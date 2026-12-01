#!/bin/bash
# Shared helpers. Source this file; do not run it.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/build"
SRC="$BUILD/src"
DL="$BUILD/downloads"
OUT="$BUILD/out"
# shellcheck source=pins.env
. "$ROOT/scripts/pins.env"

say()  { printf '\033[1m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[33mwarning: %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[31merror: %s\033[0m\n' "$*" >&2; exit 1; }

need() { command -v "$1" >/dev/null 2>&1 || die "missing tool: $1 ($2)"; }

sha_check() { # file expected-sha256
  local got; got="$(shasum -a 256 "$1" | cut -d' ' -f1)"
  [ "$got" = "$2" ] || die "SHA-256 mismatch for $(basename "$1"): got $got, expected $2"
}

fetch() { # url dest [sha256]
  mkdir -p "$(dirname "$2")"
  if [ ! -s "$2" ]; then curl -fsSL --retry 3 -o "$2.part" "$1" && mv "$2.part" "$2"; fi
  [ -z "${3:-}" ] || sha_check "$2" "$3"
}

clone_at() { # url rev dir
  if [ ! -d "$3/.git" ]; then git clone -q --no-checkout "$1" "$3"; fi
  git -C "$3" checkout -q --detach "$2"
}

require_macos_tools() {
  [ "$(uname -s)" = Darwin ] || die "this must run on macOS"
  need xcrun "install the Xcode command line tools: xcode-select --install"
  need git git; need curl curl; need python3 python3; need patch patch
  xcrun --show-sdk-path >/dev/null 2>&1 || die "no macOS SDK found (xcode-select --install)"
}
