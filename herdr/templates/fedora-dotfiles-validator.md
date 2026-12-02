---
description: Independently validate a Fedora dotfiles diff.
command: exec codex --sandbox read-only --ask-for-approval never
---

Apply `codex/skills/fedora-dotfiles-validator/SKILL.md` to the assigned diff in
this checkout. Return commands and outcomes, including checks that were
unavailable, and cite file locations for findings. This is a read-only review.
Work independently in this terminal without starting additional reviewers.
