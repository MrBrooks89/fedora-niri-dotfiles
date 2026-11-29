# Screen Recorder

This local plugin is based on the MIT-licensed Noctalia Screen Recorder 1.5.0
from [Noctalia's official plugins](https://github.com/noctalia-dev/official-plugins/tree/main/screen_recorder).

- **Mod+F9** starts recording or stops and saves the active capture.

- **Mod+F10** pauses or resumes a regular recording. The bar shows a pause icon
  after GPU Screen Recorder confirms the change.

- Both actions are also available under **Command Center → Capture**.

Pause requires GPU Screen Recorder with `gsr-cli` and `-ipc` support, such as
the 7.0 Flatpak. The local plugin uses a separate socket for each recording.
Replay keeps the upstream controls.

On a machine with a GUI-managed plugin list, disable
`noctalia/screen_recorder` and enable `mrbrooks/screen_recorder` after loading
the updated tracked configuration. If the GUI has saved custom recorder
settings, apply them under the new plugin ID.
