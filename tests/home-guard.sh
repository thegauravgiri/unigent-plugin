#!/usr/bin/env bash
# home-guard.sh: exits non-zero (with the reason) when the e2e suite would touch a real home. Run first by e2e.sh.
# It fails when HOME is the account's real home directory, or when the unigent home (UNIGENT_HOME, or the one
# ~/.config/unigent/home points to) lies outside HOME. UNIGENT_TEST_REAL_HOME overrides the "real home" lookup
# (used by the suite to test this guard); UNIGENT_TEST_ALLOW_HOME=1 skips the first check for a disposable container
# whose HOME is also its account's home.
REAL=${UNIGENT_TEST_REAL_HOME:-$(python3 -c 'import os,pwd;print(pwd.getpwuid(os.getuid()).pw_dir)' 2>/dev/null)}
inside() { case "$(cd "$2" 2>/dev/null && pwd -P)/" in "$(cd "$1" && pwd -P)"/*) return 0 ;; *) return 1 ;; esac; }
H=${HOME:-}
[ -n "$H" ] && [ -d "$H" ] || { echo "guard: HOME is unset or missing" >&2; exit 1; }
if [ "${UNIGENT_TEST_ALLOW_HOME:-0}" != 1 ] && [ -n "$REAL" ] && [ -d "$REAL" ] && [ "$(cd "$H" && pwd -P)" = "$(cd "$REAL" && pwd -P)" ]; then
  echo "guard: HOME is your real home ($REAL). Run the suite in a throwaway one: env -i HOME=\"\$(mktemp -d)\" PATH=/usr/bin:/bin bash tests/e2e.sh" >&2; exit 1
fi
UH=${UNIGENT_HOME:-$(cat "$H/.config/unigent/home" 2>/dev/null || true)}
if [ -n "$UH" ] && ! inside "$H" "$UH"; then
  echo "guard: the unigent home ($UH) is outside HOME ($H); the suite would write into it. Unset UNIGENT_HOME." >&2; exit 1
fi
exit 0
