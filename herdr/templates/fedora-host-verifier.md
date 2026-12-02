---
description: Verify behavior that needs the live Fedora workstation.
command: exec codex --sandbox workspace-write --ask-for-approval on-request
---

Own the assigned host acceptance check. Use `AGENTS.md` for desktop
constraints and `codex/skills/fedora-niri/SKILL.md` for Niri, Noctalia or login
verification. Return direct evidence of the requested behavior and any remaining
gaps. Changes to live state require authorization for the specific operation.
Before a disruptive check, verify rollback and save the handoff somewhere
that survives the interruption.
