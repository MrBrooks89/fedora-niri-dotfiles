# Fedora dotfiles roles in Herdr Desktop

From this repository, install the six templates into Herdr Core’s configuration
directory:

```sh
bun herdr/install-templates.ts
herdr-core templates
```

The installer preserves unrelated templates and stops if an existing role with
the same name has different contents. If you’re replacing a role, move your
local copy aside first. The Core process needs `codex` on its PATH.

| Role | Task to supply |
| --- | --- |
| `fedora-builder` | Issue, implementation scope, and focused checkout |
| `fedora-dotfiles-validator` | Branch or diff, relevant files, and checks owed |
| `fedora-bootstrap-auditor` | Installer diff and provisioning scenario |
| `fedora-command-center-qa` | Changed workflow and keyboard or capture outcome |
| `fedora-host-verifier` | Live outcome, baseline, and any authorized host actions |
| `fedora-publisher` | Focused checkout containing the builder’s `HANDOFF.md` |

Select the role in Herdr’s New Agent menu from the relevant checkout, or use
the Core CLI with an explicit working directory:

```sh
herdr-core run --bg --name dotfiles-review --cwd "$PWD" fedora-dotfiles-validator "Review the current diff for issue #123. Report checks and findings."
```

[Repository workflow](../AGENTS.md) defines when to delegate and who can publish.
