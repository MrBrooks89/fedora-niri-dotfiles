# GitHub Issues

Use the `gh` CLI for issues and specs in `MrBrooks89/fedora-niri-dotfiles`.
Before creating the first issue in a session, verify the target with
`gh repo view --json nameWithOwner`.

- Publishing to the issue tracker means creating a GitHub issue with
  `gh issue create`. Use `--body-file` for a multiline body.

- Fetching a ticket means reading it with
  `gh issue view <number> --json number,title,body,labels,comments`.

- Use `gh issue list` with the relevant state and label filters. Use
  `gh issue edit` to apply or remove triage labels. Post the resolution
  before closing an issue.

- Use GitHub sub-issues for parent-child relationships and native issue
  dependencies for blockers. A ticket is ready to start when all its
  blockers are closed.

**PRs as a request surface: no.**
