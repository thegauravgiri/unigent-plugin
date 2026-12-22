# Critique, round 2 (same verifier, on 1136464)
Verdict: fail, three narrow issues. Round 1's findings are resolved, except number 1 while a banner shows.
1. The last option's label swallowed the text below it. Fixed: a label ends with its line.
2. After closing a banner or leaving peek by its button, the panel still thought that button had the focus, so Enter did nothing. Fixed: both forget it.
3. The "Open chat?" banner over a question pushed the tabs off a short pane. Fixed: the detail's body waits until the banner closes when both do not fit.
Taste: 4. one long name cut every note harder at 70 columns: fixed (the name column grows to 20 there, not 24). 5. on a 42x24 pane `more ▸` sits directly under the last field: left as it is, the pane has no row to spare.

Each fix has a test. This was the last review round allowed, so nobody but the lead has reviewed these last fixes.
Not covered by any test: how the live terminal routes keys and focus, and the real colours.
