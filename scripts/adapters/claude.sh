# Adapter for Claude Code (sourced through `adapter claude <verb>` in lib.sh). These are unigent's claude calls,
# as they were; a change in the research-preview CLI is fixed here.
#
# The interface every adapter has: available, capabilities, list [--all], start, resume, stop, send, result, remove.
adapter_available() { command -v claude >/dev/null 2>&1; }
adapter_capabilities() {
  cat <<'C'
live-message yes (the orchestrator, with SendMessage)
needs-input-signal yes
helpers yes (L2 one, L3 three)
auto-resume yes
usage yes
push yes (task branch only, when you ask)
deploy-tasks yes (on your word)
C
}
adapter_list() { claude agents --json "$@"; }
adapter_start() { claude "$@"; }                        # adapter_start <claude --bg options> -- <prompt>
adapter_resume() { claude --resume "$@"; }              # adapter_resume <session id> <options> -- <message>
adapter_stop() { claude stop "$1"; }                    # keeps the conversation
adapter_send() { die "a Claude session is messaged by the orchestrator (SendMessage), not by a script"; }
adapter_result() { cat "$(task_home "$1" "$2")/result.md"; }   # adapter_result <project path> <task id>
adapter_remove() { claude rm "$@"; }
