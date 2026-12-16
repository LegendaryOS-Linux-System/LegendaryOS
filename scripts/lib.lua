#!/usr/bin/env bash
# Wspolne funkcje skryptow budowy LegendaryOS.
log()  { printf '\033[38;2;155;77;255m[legendaryos]\033[0m %s\n' "$*"; }
warn() { printf '\033[33m[legendaryos] UWAGA:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[31m[legendaryos] BLAD:\033[0m %s\n' "$*" >&2; exit 1; }

# Wyrzuca komentarze i puste linie z pliku z listami pakietow.
strip_list() { sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e '/^$/d' "$@"; }
