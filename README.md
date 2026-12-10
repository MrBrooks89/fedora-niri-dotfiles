# Fedora 44 Minimal + niri / Noctalia Workstation

This repository is a reproducible Fedora workstation build based on **Fedora Everything 44 → Minimal Install**.

Primary desktop stack:

```text
Fedora 44 Minimal
        │
        ▼
      greetd
        │
        ▼
Noctalia Greeter
        │
        ▼
      niri
        │
        ▼
    Noctalia
```

## Validation

Run the same check inventory as CI from the repository root with
`bun validation/validate.ts`. It checks the contribution against
`origin/main` and also checks uncommitted changes. For a different base,
pass `--base <ref>`. The runner reports skipped checks and exits nonzero if
a check fails. Install Zsh, GLib's `gio`, Desktop File Utils, and Luau to
enable their regression suites. Set `LUAU_BIN` if your Luau binary uses a different path. Niri and
Noctalia validators run when their binaries are available.

## Repository layout

Expected layout:

```text
fedora-niri-dotfiles/
├── btop/
├── codex/
│   └── skills/
├── chatgpt/
│   ├── RPM-GPG-KEY-chatgpt
│   ├── chatgpt.desktop
│   └── chatgpt.repo
├── kitty/
├── niri/
│   └── config.kdl
├── nvim/
├── noctalia/
│   ├── config.toml
│   └── plugins/command-center/
├── noctalia-greeter/
│   ├── greeter.toml
│   └── sync.toml
├── reminders/
│   ├── fedora-reminder
│   └── install.sh
├── satty/
├── webapps/
│   ├── fedora-web-app
│   └── tests/
├── .zshrc
├── starship.toml
├── .gitignore
├── README.md
├── install-noctalia-greeter.sh
├── configure-noctalia-greeter.sh
└── bootstrap-fedora44-niri-v3.sh
```

The bootstrap script creates symlinks:

```text
repo/.zshrc            → ~/.zshrc
repo/starship.toml     → copied to ~/.config/starship.toml
repo/kitty             → ~/.config/kitty
repo/niri              → ~/.config/niri
repo/nvim              → ~/.config/nvim
repo/btop              → ~/.config/btop
repo/noctalia          → ~/.config/noctalia
repo/satty             → ~/.config/satty
repo/codex/skills/*    → ~/.codex/skills/<skill-name>
repo/chatgpt/chatgpt.desktop
                       → ~/.local/share/applications/chatgpt.desktop
repo/webapps/fedora-web-app
                       → ~/.local/bin/fedora-web-app
```

Existing configs are backed up before links are created.

The bootstrap also links `reminders/fedora-reminder` into `~/.local/bin`. The
CLI uses persistent systemd user timers for countdown reminders. Expiry plays
the Freedesktop alarm sound through `canberra-gtk-play` and sends a graphical
notification; if audio is unavailable, the visual reminder still succeeds:

```bash
fedora-reminder add 10m "Check the oven"
fedora-reminder list
fedora-reminder cancel REMINDER_ID
fedora-reminder clear
```

Bootstrap installs `libnotify`, `libcanberra-gtk3`, and
`sound-theme-freedesktop` for visual and audible delivery.

The tracked Starship file is an installation seed. Bootstrap copies it to
`~/.config/starship.toml` on first install and preserves the live file on reruns.
Noctalia can rewrite its wallpaper-derived palette without modifying the Git
checkout.

The bootstrap discovers the invoking non-root account, UID, and home directory
from the local system. Tracked configuration uses `$HOME` or XDG paths, and the
greeter configuration is rendered with that account at install time. The repo
can therefore be cloned to any location and used with a username chosen during
Fedora installation; it does not rewrite tracked files with that username.

Some settings remain intentionally machine- or preference-specific, including
monitor layout, weather location, static networking, and the personal package
selection. Review those before installing the setup for someone else. Names
such as `mrbrooks/command-center` are stable Noctalia plugin identifiers, not
Linux usernames or home-directory assumptions.

Noctalia-generated Niri, Kitty, and btop theme outputs are intentionally ignored
by Git. On a fresh clone, the bootstrap creates valid fallback files before it
links the configurations. Noctalia replaces those fallbacks after it starts and
applies the configured templates.

---

## Fresh install using this repository

### 1. Install Fedora

Use:

```text
Fedora Everything 44
Network Install
x86_64
```

Choose **Minimal Install**.

### 2. Update and install Git

```bash
sudo dnf upgrade --refresh
sudo dnf install git
```

### 3. Clone this repository

SSH:

```bash
git clone git@github.com:MrBrooks89/fedora-niri-dotfiles.git ~/.dotfiles
```

HTTPS is easier on a brand-new machine if your GitHub SSH key is not installed yet:

```bash
git clone https://github.com/MrBrooks89/fedora-niri-dotfiles.git ~/.dotfiles
```

Then:

```bash
cd ~/.dotfiles
chmod +x bootstrap-fedora44-niri-v3.sh
```

### 4. Run the bootstrap

Because the script lives inside this repo, **no dotfiles option is required**:

```bash
./bootstrap-fedora44-niri-v3.sh
```

The script automatically uses its own directory as the dotfiles source.
It must be run as the intended desktop user, not with `sudo`; privileged steps
prompt through `sudo` individually.

To install the configured Niri and Noctalia desktop and graphical login with
Firefox as the only browser provisioned by bootstrap:

```bash
./bootstrap-fedora44-niri-v3.sh --lightweight
```

The lightweight profile keeps Kitty, Zsh, Starship, eza, Neovim, btop, Dolphin,
networking and firmware, DDC/CI, screenshots, clipboard, color picker, and OCR.
It skips Chromium, managed Chromium web apps (including Outlook), LibreOffice,
ChatGPT, Teams for Linux, Joplin, reminders, and standalone development packages
such as Go, Ruff, and pip. It leaves previously installed software in place.
Use individual flags to add features, including `--with-satty-copr` for Satty.
GPU Screen Recorder is installed separately. `--lightweight` and `--all` are
mutually exclusive. Add `--dry-run` to preview either profile.

Both profiles use the same Niri and Noctalia configuration. Shortcuts and menu
actions such as Mod+G for ChatGPT, Outlook, reminders, Satty annotation, and
screen recording may still appear. They require the corresponding software.

A fuller install:

```bash
./bootstrap-fedora44-niri-v3.sh \
    --with-nerd-font \
    --with-satty-copr \
    --with-docker \
    --with-containerlab
```

To also configure the static network profile interactively:

```bash
./bootstrap-fedora44-niri-v3.sh --all
```

Then reboot:

```bash
sudo reboot
```

---

## Using a different dotfiles repository

The same bootstrap can use another dotfiles repository instead of the repo containing the script.

Example:

```bash
./bootstrap-fedora44-niri-v3.sh \
    --dotfiles-repo https://github.com/anotheruser/dotfiles.git
```

The alternate repo is cloned to:

```text
~/.dotfiles-external
```

You can choose another destination:

```bash
./bootstrap-fedora44-niri-v3.sh \
    --dotfiles-repo https://github.com/anotheruser/dotfiles.git \
    --dotfiles-dir ~/.my-dotfiles
```

Use a specific branch:

```bash
./bootstrap-fedora44-niri-v3.sh \
    --dotfiles-repo https://github.com/anotheruser/dotfiles.git \
    --dotfiles-branch main
```

Use `--dry-run` to see the selected source, branch, and absolute destination
without cloning or fetching. Relative paths resolve from the directory where
you invoke bootstrap. An existing destination must be a Git checkout whose
`origin` matches `--dotfiles-repo`. Install Git before using an alternate
checkout. A mismatch or a missing required input stops bootstrap before package,
desktop, or home configuration changes. Without `--dotfiles-branch`, an existing
checkout uses its current branch and a fresh clone uses the remote default branch.

If an alternate Niri configuration keeps a binding to
`~/.config/niri/screenshot.sh`, the alternate repository must ship its own
executable `niri/screenshot.sh`. Bootstrap no longer generates that helper.

The alternate repo must include these executable files and readable greeter
inputs. With `--lightweight`, the web app and reminder files are optional.

```text
webapps/fedora-web-app
reminders/install.sh
reminders/fedora-reminder
install-noctalia-greeter.sh
configure-noctalia-greeter.sh
noctalia-greeter/greeter.toml
noctalia-greeter/sync.toml
noctalia-greeter/noctalia-greeter.conf
noctalia-greeter/password-hint-contrast.patch
```

Bootstrap takes the ChatGPT RPM repository definition and signing key from its
own checkout. User configuration in the alternate checkout follows this layout:

```text
.zshrc
starship.toml
kitty/
niri/
nvim/
btop/
noctalia/
satty/
codex/skills/
```

---

## Core packages

The bootstrap installs common CLI and development tools including:

```text
zsh
neovim
eza
starship
git
curl
wget
tmux
btop
ripgrep
fd
jq
python3
ruff
gcc/g++
make
pciutils
usbutils
rfkill
```

### Neovim Python formatting

Python buffers use four-space indentation and run Ruff before each save. Use
`<leader>cf` to format manually, `:FormatDisable` to pause automatic formatting
globally, or `:FormatDisable!` to pause it for only the current buffer. Run
`:FormatEnable` to turn formatting back on.

Desktop stack:

```text
niri
Noctalia
Kitty
Firefox
Joplin
ChatGPT
PipeWire
WirePlumber
polkit
xdg-user-dirs
xdg-desktop-portal
xdg-desktop-portal-gtk
xdg-desktop-portal-kde
```

Joplin is installed by default from the `taw/joplin` COPR repository. The
bootstrap installs the COPR support plugin, enables that repository, and then
installs the `joplin` package:

```bash
sudo dnf -y install dnf-plugins-core
sudo dnf -y copr enable taw/joplin
sudo dnf -y install joplin
```

ChatGPT is installed by default from OpenAI's signed Linux RPM repository. The
bootstrap installs the tracked `Codex Linux Repository` public key and repository
definition before installing the latest available `chatgpt` package. The RPM
repository remains enabled so normal Fedora updates can update ChatGPT.

Login stack:

```text
greetd
Noctalia Greeter (pinned source build)
```

### Noctalia Greeter

The bootstrap builds the official Noctalia Greeter revision pinned in
`install-noctalia-greeter.sh`, installs its binaries under `/usr/local`, and
configures greetd to launch Niri. Stable appearance and authentication settings
live in `noctalia-greeter/greeter.toml`. The configure script stages the detected
login account and the Niri session into both configurations. Noctalia's
`greeter-sync` command owns mutable theme, wallpaper, and output state in
`/var/lib/noctalia-greeter/sync.toml`. On first install, the tracked
`noctalia-greeter/sync.toml` seeds the pinned greeter's visible Shutdown and
Restart controls; later installs preserve the live mutable file. The pinned
revision parses a suspend command but does not render a suspend control, so the
seed intentionally exposes only the two complete upstream actions. The greeter
uses its built-in fallback chain (`systemctl`, `loginctl`, and the matching
`poweroff` or `reboot` executables) rather than running repository-provided
privileged shell commands. The installer also
places a tmpfiles override under `/etc/tmpfiles.d` because the upstream rule
assumes a separate `greeter` account while this setup runs the greeter as
`greetd`. Configuration also derives the next-boot user-sessions override from
Fedora's installed unit, removing `network.target` from its `After=` ordering.
Rerun greeter configuration after a systemd update to regenerate that override.

To reinstall or update the pinned build:

```bash
./install-noctalia-greeter.sh
noctalia msg greeter-sync
systemctl is-enabled greetd
systemctl status display-manager --no-pager
```

greetd and Noctalia Greeter are the sole login stack. GDM, GNOME Shell, GNOME
Session, Control Center, and the remaining GNOME desktop services were removed
after login and Niri startup passed a real reboot test. GNOME-named runtime
libraries, settings schemas, keyring, and PAM integration may remain when other
applications depend on them; they are not a GNOME desktop fallback.

If login recovery is needed, switch to a TTY and inspect greetd before changing
its configuration:

```bash
systemctl status greetd --no-pager
journalctl -b -u greetd --no-pager
./install-noctalia-greeter.sh
sudo systemctl enable greetd
```

---

## Wi-Fi support

Fedora Minimal may not include all wireless firmware/packages that a full desktop edition normally pulls in.

The bootstrap now installs:

```text
NetworkManager-wifi
wpa_supplicant
wireless-regdb
linux-firmware
iwlwifi-mvm-firmware
```

`iwlwifi-mvm-firmware` was required for an Intel Wireless-AC 9260. Without it, the kernel could see the card and load `iwlwifi`, but failed with messages like:

```text
Direct firmware load for iwlwifi-9260-th-b0-jf-b0-46.ucode failed
no suitable firmware found!
```

Useful checks:

```bash
nmcli device status
rfkill list
lspci -nnk | grep -A5 -Ei 'network|wireless'
```

Kernel/firmware troubleshooting:

```bash
sudo journalctl -k -b | grep -iE 'iwl|wifi|firmware'
```

---

## Network configuration

Current static LAN example:

```text
Address: 192.168.4.112/24
Gateway: 192.168.4.1
DNS:     192.168.4.1
```

Run the interactive network setup with:

```bash
./bootstrap-fedora44-niri-v3.sh --configure-network
```

Manual example:

```bash
nmcli connection show
```

```bash
sudo nmcli connection modify "Wired connection 1" \
    ipv4.method manual \
    ipv4.addresses 192.168.4.112/24 \
    ipv4.gateway 192.168.4.1 \
    ipv4.dns 192.168.4.1
```

---

## Zsh + Starship

Zsh is configured as the login shell.

Starship is installed to:

```text
~/.local/bin/starship
```

The repo `.zshrc` should include:

```bash
eval "$(starship init zsh)"
```

Starship config:

```text
~/.config/starship.toml
```

This is a runtime copy of the repository's `starship.toml` seed. Noctalia's
built-in Starship template updates its palette as wallpapers change; those
generated color changes are intentionally not tracked by Git.

---

## Fonts

The Fedora JetBrains Mono package is installed by default.

For prompt icons and Nerd Font glyphs:

```bash
./bootstrap-fedora44-niri-v3.sh --with-nerd-font
```

Verify:

```bash
fc-match "JetBrainsMono Nerd Font"
```

---

## niri + Noctalia

niri config:

```text
~/.config/niri/config.kdl
```

Noctalia startup:

```kdl
spawn-at-startup "noctalia"
```

Noctalia v5 IPC syntax:

```bash
noctalia msg <command>
```

Power/session menu example:

```kdl
Mod+P { spawn-sh "noctalia msg panel-toggle session"; }
```

### Command center

`Mod+Space` opens the custom native Noctalia panel at
`noctalia/plugins/command-center/`. Its root contains six categories and its
search covers installed desktop applications plus leaf actions. `Tools →
Sharing → Open LocalSend` launches LocalSend's supported graphical sharing
workflow, and `Tools → Sharing → Open Outlook Web App` launches the managed
Outlook preset. The remaining launcher shortcuts open Noctalia's focused
utility providers directly:

- `Mod+D` opens the calculator (`/calc`).
- `Mod+Shift+D` opens the emoji picker (`/emo`).
- `Mod+G` launches ChatGPT using native Wayland.

Keyboard controls:

| Key | Action |
| --- | --- |
| Type | Search applications and actions |
| `Up` / `Down` | Move the highlighted selection and follow it through the list |
| `Right` / `Enter` | Open the selected category or action |
| `Alt+Left` | Return to the category root |
| `Escape` | Close the panel |

The plugin keeps UI code in `panel.luau`, stable action-ID dispatch in
`dispatch-action.sh`, and capture operations in `capture-tools.sh`. Manifest
changes such as `capture_keys` are loaded only when the plugin starts; reload it
with:

```bash
noctalia msg plugins disable mrbrooks/command-center
noctalia msg plugins enable mrbrooks/command-center
```

For ordinary Noctalia configuration changes, use
`noctalia msg config-reload` instead.

Validate niri config:

```bash
niri validate
```

### LocalSend

LocalSend is optional and is installed from the LocalSend project's supported
Linux distribution channel, Flathub. Enable the declarative, per-user install
during bootstrap with:

```bash
./bootstrap-fedora44-niri-v3.sh --with-localsend
```

The bootstrap installs Fedora's `flatpak` and `firewalld` packages, adds Flathub
only when it is not already configured for the desktop user, and installs
`org.localsend.localsend_app`. It enables firewalld and allows LocalSend's
incoming TCP and UDP traffic on port `53317` in the zone assigned to the
default-route interface. If that interface has no explicit zone, the firewalld
default zone is used. Both the live and permanent rules are configured
idempotently, so transfers work immediately and after a reboot. `--all` also
includes LocalSend.

In the command center, choose `Tools → Sharing → Open LocalSend`. The action
uses Flatpak's normal application launcher and deliberately does not expose
clipboard, file, or folder send shortcuts: LocalSend's documented desktop UI
does not document a command-line send interface for the selected Flathub GUI
distribution. If the app is not installed, the action displays a notification
explaining how to add it instead of failing silently.

LocalSend documents that incoming TCP and UDP on port `53317` must be allowed
for nearby-device transfers. See the upstream [LocalSend README](https://github.com/localsend/localsend#readme)
and its [Flathub listing](https://flathub.org/apps/org.localsend.localsend_app).

### Web apps

The bootstrap installs Fedora's `chromium` package and links the reusable
`fedora-web-app` command into `~/.local/bin`. It also provisions Outlook as a
managed web app at `https://outlook.cloud.microsoft/mail/`. Chromium launches
each web app natively on Wayland with `--ozone-platform=wayland --app=URL`.
Before linking or provisioning, bootstrap verifies that the selected dotfiles
repository contains `webapps/fedora-web-app` as a regular executable; it then
uses that verified source directly rather than any pre-existing home command.

Run `fedora-web-app` in a terminal for an interactive name-and-URL prompt, or
use its safe noninteractive form for scripts and presets:

```bash
fedora-web-app add --id docs --name "Project Docs" --url https://docs.example.com/
fedora-web-app preset outlook
fedora-web-app list
fedora-web-app remove --id docs
```

The manager accepts only HTTP(S) URLs without credentials, whitespace, or
backslashes, and restricts names and IDs before writing XDG desktop entries.
It stores metadata and launchers under `$XDG_DATA_HOME` (or
`$HOME/.local/share` when unset); a relative `XDG_DATA_HOME` is ignored safely
in favor of `$HOME/.local/share`.
Generated entries invoke the
manager with a fixed ID, so URLs are never interpolated into shell commands or
executed from desktop-entry content. The Fedora `chromium` package supplies
the `chromium-browser` launcher and icon used by these entries. Generated
`Exec` values use the fixed `fedora-web-app` command name rather than a clone
path, keeping field-code-like percent sequences and reserved path characters
out of Desktop Entry string and argument parsing.

### ChatGPT desktop

The bootstrap installs the official OpenAI `chatgpt` RPM and links the tracked
desktop entry to `~/.local/share/applications/chatgpt.desktop`. Both that menu
entry and the `Mod+G` Niri shortcut launch:

```bash
chatgpt --ozone-platform=wayland
```

This keeps ChatGPT native to Wayland while leaving the RPM-owned desktop entry
under `/usr/share/applications` untouched. The user entry takes precedence and
is not overwritten by package updates. If ChatGPT was installed after the
command center had already indexed applications, reload that plugin once:

```bash
noctalia msg plugins disable mrbrooks/command-center
noctalia msg plugins enable mrbrooks/command-center
```

---

## GTK / libadwaita dark mode

Persistent dark-mode preference:

```bash
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
gsettings set org.gnome.desktop.interface gtk-theme 'Adwaita-dark'
```

Verify:

```bash
gsettings get org.gnome.desktop.interface color-scheme
gsettings get org.gnome.desktop.interface gtk-theme
```

Qt applications such as Dolphin use Fedora's Qt GTK integration through Niri's
`QT_QPA_PLATFORMTHEME=gtk3` environment setting. The GTK 3 platform theme does
not consume libadwaita's `color-scheme` preference, so Niri also exports
`GTK_THEME=Adwaita:dark`. This keeps Dolphin dark without requiring `qt6ct` or
Kvantum.

Useful discovery commands:

```bash
gsettings list-schemas
gsettings list-recursively org.gnome.desktop.interface
gsettings describe org.gnome.desktop.interface color-scheme
gsettings range org.gnome.desktop.interface color-scheme
```

---

## XDG desktop portals

The KDE file chooser portal is preferred for niri.

Config:

```text
~/.config/xdg-desktop-portal/niri-portals.conf
```

```ini
[preferred]
default=gtk;
org.freedesktop.impl.portal.FileChooser=kde;
```

This is important for Firefox file/attachment dialogs.

Check:

```bash
systemctl --user status xdg-desktop-portal
```

---

## Screenshots

The custom command center's Capture category provides:

- Region, focused-window, focused-output, and all-output screenshots
- Region annotation with Satty
- Noctalia screen recording
- Color picking and clipboard copy
- OCR of a selected region to the clipboard
- Direct access to the screenshots folder

Normal screenshot actions save directly under:

```text
~/Pictures/Screenshots
```

The capture implementation uses Niri for the focused window/output and
Grim/Slurp for regions or all outputs. Satty handles annotation, `wl-copy`
handles clipboard output, and Tesseract handles OCR.

`Mod+S` and **Capture → Annotate Region** both run the command center's
`annotate` action, which saves to unique paths in the Screenshots folder and
cleans up when canceled.

The underlying stack is:

```text
slurp → grim → Satty
```

`Print` opens Niri's native screenshot interface.

Satty is provided through the `mineiro/satty` COPR rather than Fedora's default
repositories. Enable that optional source and install Satty with:

```bash
./bootstrap-fedora44-niri-v3.sh --with-satty-copr
```

---

## Gaming

The optional gaming bundle enables RPM Fusion and installs:

- Steam and its controller udev rules
- ProtonUp-rs in `~/.local/bin`
- Heroic Games Launcher from Flathub
- GameMode, Gamescope, and MangoHud
- LACT GPU controls and its enabled `lactd` system service from `ilyaz/LACT`
- USB and Bluetooth Xbox controller support through the kernel `xpad`/`uhid`
  modules, BlueZ tools, and Fedora's joystick support package

```bash
./bootstrap-fedora44-niri-v3.sh --with-gaming
```

USB controllers should be detected automatically after connecting the cable.
To pair an Xbox controller over Bluetooth, hold its pairing button until the
Xbox light flashes rapidly, then run:

```bash
bluetoothctl
power on
agent on
default-agent
scan on
```

After the controller appears, use its reported MAC address:

```text
scan off
pair XX:XX:XX:XX:XX:XX
trust XX:XX:XX:XX:XX:XX
connect XX:XX:XX:XX:XX:XX
quit
```

## OpenAI Codex + usage widget

Install the Codex CLI and the CodexBar usage helper:

```bash
./bootstrap-fedora44-niri-v3.sh --with-codex
```

Then run `codex` once and sign in. `Mod+A` opens Codex in Kitty, starting in
`~/Work`. You can inspect usage manually with:

```bash
codexbar usage --format json --json-only
```

For OpenCode Go billing, the tracked `noctalia/config.toml` instead declares
the community plugin source, enables **Opencode Go Usage**
(`zumik3-del/opencode-go-usage`), and places its bar widget on the right side
of the bar. After the bootstrap links that configuration, Noctalia should
fetch and activate it. If the plugin has not yet been materialized, finish it
from the UI:

1. Open **Noctalia Settings → Plugins** and install/enable
   **Opencode Go Usage**, then paste your OpenCode Go API key (`oc_sk_...`)
   into its **API key** setting. The key is stored by Noctalia in its GUI
   state file (`~/.local/state/noctalia/settings.toml`); never commit it to
   this repository.
2. Open **Bar**, choose the desired section, and add
   `zumik3-del/opencode-go-usage:bar`.

The capsule reports the selected limit (5-hour by default, tracked as
`bar_limit = "5h"`) and opens its usage panel on left-click. The tracked
poll interval is 300 seconds; the panel's Refresh button forces an immediate
poll. The plugin polls `https://opencode.ai/zen/go/v1/usage` directly and
does not need the CodexBar CLI.

Alongside the quota capsule, the tracked config enables **OpenCode Monitor**
(`faented/opencode-monitor`). It is a read-only live view of local OpenCode
sessions — running activity, permission/input waits, subagents, and recent
sessions with tokens and cost — backed by a service that polls the local
OpenCode v2 API (`~/.local/state/opencode/service.json`) every 2 seconds by
default. It never sends prompts or answers permissions; do that in the
OpenCode TUI. Left-clicking its bar widget opens the panel, or run
`noctalia msg panel-toggle faented/opencode-monitor:panel`.

### Codex desktop guidance

The repository includes two instruction layers for Codex:

- `AGENTS.md` describes repository conventions, validation commands, and automatic
  Codex subagent delegation for Fedora configuration changes.
- `codex/skills/fedora-niri/` provides general Fedora/Niri/Noctalia guidance.
- `codex/skills/fedora-dotfiles-validator/` performs read-only pre-commit and
  pre-PR validation.
- `codex/skills/noctalia-command-center-qa/` reviews the command center,
  keyboard navigation, application launching, and capture workflows.
- `codex/skills/fedora-bootstrap-auditor/` audits bootstrap safety, portability,
  package coverage, and repeatability without running installation.

When you ask Codex to implement or fix Fedora configuration, the lead agent
spawns an independent validator and the relevant bootstrap or command-center
reviewers automatically. The lead implements the change and addresses their
findings. This uses Codex's native subagents and needs no separate team launcher.
Open a new Codex conversation in this repository to load updated `AGENTS.md`
instructions. If that session lacks subagent tools, Codex reports the limitation
and runs the checks locally.

The bootstrap links every tracked skill into `~/.codex/skills/`. Restart Codex
after the first installation so it discovers them. Authentication and session
data remain in `~/.codex` and are intentionally not tracked.

## Docker + containerlab

Docker:

```bash
./bootstrap-fedora44-niri-v3.sh --with-docker
```

The bootstrap creates the `docker` group if needed and adds the installing
user to it automatically. If that membership is new, log out and back in once
before running Docker without `sudo`.

Containerlab:

```bash
./bootstrap-fedora44-niri-v3.sh --with-containerlab
```

The bootstrap also configures the required group memberships automatically:

```text
docker
clab_admins
```

Verify:

```bash
id
docker ps
containerlab version
```

After group changes, fully log out and back in.

---

## Updating dotfiles

Because the live configs are symlinked to the Git checkout, editing the normal config path edits the repository directly.

The `main` branch is protected. Update it first, then make each change on a
focused branch and merge it through a pull request:

Example:

```bash
cd ~/.dotfiles
git switch main
git pull --ff-only
git switch -c update/short-description
nvim ~/.config/niri/config.kdl
```

Validate, commit, push, and open the pull request:

```bash
git status
git diff
git diff --check
git add path/to/changed-file
git commit -m "Update desktop configuration"
git push --set-upstream origin update/short-description
gh pr create
```

Direct pushes, force pushes, and deletion of `main` are blocked. Pull request
conversations must be resolved before merging; an approving review is not
required while the repository has one maintainer.

---

## Quick rebuild

```bash
sudo dnf install git

git clone https://github.com/MrBrooks89/fedora-niri-dotfiles.git ~/.dotfiles
cd ~/.dotfiles
chmod +x bootstrap-fedora44-niri-v3.sh

./bootstrap-fedora44-niri-v3.sh \
    --with-nerd-font \
    --with-satty-copr \
    --with-docker \
    --with-containerlab

sudo reboot
```

After reboot:

```text
Noctalia Greeter
 ↓
niri
 ↓
Noctalia
 ↓
Kitty / Zsh / Starship
 ↓
Git-backed dotfiles
```

The repository is the source of truth for the workstation configuration.
