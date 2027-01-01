# Adapter for the Antigravity CLI (agy), sourced through `adapter agy <verb>` in lib.sh. The work is in agy.py.
# What agy cannot do is said to be unsupported and refused; nothing stands in for it.
adapter_available() {
  case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) return 1 ;; esac
  command -v agy >/dev/null 2>&1
}
adapter_capabilities() {
  cat <<'C'
live-message no
needs-input-signal no (a question ends the turn: Status: needs input)
helpers no (L0-L2 with Helper: none)
auto-resume no
usage no
push no (never; unigent push is yours)
deploy-tasks no (refused: a deploy guard cannot be enforced)
C
}
adapter_list() { printf '[]' | pyx -I "$CODE/scripts/agy.py" merge "$@"; }
adapter_start() { pyx -I "$CODE/scripts/agy.py" start "$1"; }       # adapter_start <spec.json>
adapter_resume() { pyx -I "$CODE/scripts/agy.py" start "$1"; }      # the spec names the conversation
adapter_stop() { pyx -I "$CODE/scripts/agy.py" stop "$1"; }
adapter_send() { die "agy does not support live messaging; answer with: unigent reply <project> \"...\" (it resumes the conversation)"; }
adapter_result() { cat "$(task_home "$1" "$2")/result.md"; }
adapter_remove() { pyx -I "$CODE/scripts/agy.py" remove "$1"; }
