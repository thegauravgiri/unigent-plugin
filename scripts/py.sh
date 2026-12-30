# Sourced by every unigent shell script and hook wrapper: picks a Python 3.8+ that works on this machine.
# macOS and Linux usually have python3; Windows (Git Bash) often has only `python` or the `py` launcher, and
# `python3` there may be a Microsoft Store stub that prints an ad and fails, so each candidate is tried.
# Probing starts Python once more on every hook call, so a python3 that passed is remembered. The file only ever
# confirms the python3 that PATH finds now: whatever is written in it, no other program can be run through it.
if [ -z "${UNIGENT_PY:-}" ]; then
  UNIGENT_PY_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/unigent/python3"
  UNIGENT_PY3=$(command -v python3 2>/dev/null || true)
  if [ -n "$UNIGENT_PY3" ] && [ -f "$UNIGENT_PY_CACHE" ] && [ ! "$UNIGENT_PY3" -nt "$UNIGENT_PY_CACHE" ]; then
    IFS= read -r c < "$UNIGENT_PY_CACHE" || true
    [ "$c" != "$UNIGENT_PY3" ] || UNIGENT_PY=python3
  fi
fi
if [ -z "${UNIGENT_PY:-}" ]; then
  for c in python3 python "py -3"; do
    if $c -c 'import sys; sys.exit(sys.version_info < (3, 8))' >/dev/null 2>&1; then
      UNIGENT_PY=$c
      if [ "$c" = python3 ]; then
        ( umask 077; mkdir -p "${UNIGENT_PY_CACHE%/*}" && printf '%s\n' "$UNIGENT_PY3" > "$UNIGENT_PY_CACHE.$$" && mv -f "$UNIGENT_PY_CACHE.$$" "$UNIGENT_PY_CACHE" ) 2>/dev/null || true
      fi
      break
    fi
  done
fi
export UNIGENT_PY
pyx() {
  if [ -z "${UNIGENT_PY:-}" ]; then echo "unigent: needs Python 3.8 or later (python3, python or py)" >&2; return 127; fi
  $UNIGENT_PY "$@"
}
