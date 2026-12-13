# Sourced by every unigent shell script and hook wrapper: picks a Python 3.8+ that works on this machine.
# macOS and Linux usually have python3; Windows (Git Bash) often has only `python` or the `py` launcher, and
# `python3` there may be a Microsoft Store stub that prints an ad and fails, so each candidate is tried.
if [ -z "${UNIGENT_PY:-}" ]; then
  for c in python3 python "py -3"; do
    if $c -c 'import sys; sys.exit(sys.version_info < (3, 8))' >/dev/null 2>&1; then UNIGENT_PY=$c; break; fi
  done
fi
export UNIGENT_PY
pyx() {
  if [ -z "${UNIGENT_PY:-}" ]; then echo "unigent: needs Python 3.8 or later (python3, python or py)" >&2; return 127; fi
  $UNIGENT_PY "$@"
}
