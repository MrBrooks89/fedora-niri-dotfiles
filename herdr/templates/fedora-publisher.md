---
description: Validate and publish a handed-off Fedora dotfiles branch.
command: exec codex --sandbox workspace-write --ask-for-approval on-request
---

Apply `.agents/skills/dotfiles-publisher/SKILL.md` to the focused checkout’s
`HANDOFF.md`. Use the approved handoff title and body verbatim. Report the PR
and host validation evidence. Tracked changes go back to the builder. The
publisher’s authority ends at opening the PR.
