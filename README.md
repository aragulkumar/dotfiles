# dotfiles

Personal Arch Linux + Hyprland desktop with a macOS-style look, managed with Git
and symlinks.

The repository is the **source of truth**. Real config files in `$HOME` are
symlinks pointing back here, so editing `~/.config/hypr/hyprland.lua` edits
`~/dotfiles/config/.config/hypr/hyprland.lua` directly.

## Set up a new laptop

1. Install Arch Linux, for example with `archinstall`. The *Minimal* profile is
   enough. Create a user with sudo rights and choose **NetworkManager** for the
   network. Any username works.

2. Sign in as that user and run:

   ```bash
   sudo pacman -S --needed git
   git clone https://github.com/aragulkumar/dotfiles.git ~/dotfiles
   cd ~/dotfiles
   ./bootstrap.sh
   ```

   This downloads about 5 GB and needs about 25 GB of free disk space.

   `./bootstrap.sh --yes` runs unattended: it asks for the sudo password once and
   skips all confirmations, including yay's review of AUR build files.
   `./bootstrap.sh --dry-run` only shows what would happen.

3. Restart, then sign in on the MacTahoe login screen.

`bootstrap.sh` runs these steps in order. Each one can also be run on its own, and
running them again skips whatever is already in place.

| Step | Script                                   | What it sets up |
| ---- | ---------------------------------------- | --------------- |
| 1    | `scripts/install-packages.sh`            | All official and AUR packages, plus the CPU microcode and NVIDIA driver this machine needs |
| 2    | `install.sh`                             | Links the config files into `$HOME` |
| 3    | `scripts/install-themes.sh`              | MacTahoe GTK, icon and cursor themes, the default wallpaper, the `fetch` logo |
| 4    | `scripts/install-sandboxed-launchers.sh` | Launchers that start browsers and media apps inside Firejail |
| 5    | `scripts/install-system.sh`              | Login screen, Caps Lock as Super, never suspend, network printers, boot services, Docker without sudo |

If one part fails, for example an AUR package that does not build, the others still
continue. The end of the output names the script to run again.

### Finish by hand

These depend on you or on the new machine:

- **Git identity:** run `cp git/.gitconfig.example git/.gitconfig`, fill in your name
  and email, then run `./install.sh` again.
- **Accounts:** sign in to GitHub (`gh auth login`), browsers, Spotify, Vesktop and
  other apps, and create or copy your SSH and GPG keys.
- **Connections:** join your Wi-Fi networks and pair Bluetooth devices.
- **Display size:** `scale = 1.25` in `config/.config/hypr/hyprland.lua` suits a
  15-inch 1920x1080 screen. Change it, or use `"auto"`, for another display.
- **Older NVIDIA cards:** the driver installed is `nvidia-open`, which needs a
  GTX 16, RTX 20 or newer.
- **Tools with their own installers:** Claude Code, Neon CLI and Antigravity CLI
  are not in the package lists. The setup already tells Claude Code to leave its
  credit line out of commits and pull requests.

### Left out on purpose

This repository is public. Its files do not contain passwords, tokens, SSH or GPG
keys, the personal `git/.gitconfig`, browser profiles, Wi-Fi networks, or app
sign-ins and history.

## Repository structure

```text
dotfiles/
├── bootstrap.sh               # sets up a whole new machine
├── install.sh                 # links config files into $HOME
├── config/
│   ├── .cache/
│   │   └── nwg-dock-pinned    # Ghostty, Zen, and Nemo dock pins
│   ├── .claude/settings.json  # no Claude credit line in commits and pull requests
│   ├── .config/
│   │   ├── hypr/              # Hyprland, Hypridle, Hyprlock
│   │   ├── waybar/            # top bar
│   │   ├── rofi/              # Spotlight-style application launcher
│   │   ├── mako/              # notifications
│   │   ├── nwg-dock-hyprland/ # application dock
│   │   ├── gtk-3.0/           # GTK theme, icon, cursor, and font selection
│   │   ├── qt6ct/, kdeglobals # dark look for Qt and KDE apps
│   │   ├── environment.d/     # application menu support for GTK apps
│   │   ├── ghostty/, kitty/   # terminals
│   │   ├── zellij/            # terminal multiplexer
│   │   ├── hyprdash/          # CPU, GPU, and system dashboard
│   │   ├── fastfetch/, fetch/ # terminal greeting
│   │   ├── nvim/              # Neovim
│   │   ├── imv/               # image viewer
│   │   └── mimeapps.list      # default applications
│   └── .local/share/applications/
├── shell/
│   ├── .bashrc
│   ├── .bashrc.legacy         # archived previous bashrc (not linked)
│   └── .zshrc
├── git/
│   ├── .gitconfig             # local/private, git-ignored
│   └── .gitconfig.example     # tracked template
├── system/                    # files for /etc and /usr
│   ├── keyd/                  # Caps Lock as Super
│   ├── sddm/                  # MacTahoe login screen
│   ├── systemd/               # never suspend, keyd restart around suspend
│   └── udev/                  # wake on keyboard and touchpad
├── packages/
│   ├── pacman.txt             # official packages
│   ├── aur.txt                # AUR packages
│   └── hardware.txt           # kernel, drivers, and boot loader, for reference
└── scripts/
    ├── install-*.sh           # the bootstrap steps described above
    ├── export-packages.sh     # regenerate packages/*.txt
    ├── desktop-session-start  # starts the bar, dock, wallpaper, and so on
    ├── hyprdash               # opens the dashboard
    └── waybar-brightness
```

## How the links work

`install.sh` links each file or folder in its `MAPPINGS` array to the same place
under `$HOME`; for example, `config/.config/waybar` is linked from
`~/.config/waybar`. These are linked from somewhere else:

| Repository path                 | Linked from                               |
| ------------------------------- | ----------------------------------------- |
| `shell/.bashrc`, `shell/.zshrc` | `~/.bashrc`, `~/.zshrc`                   |
| `git/.gitconfig`                | `~/.gitconfig`                            |
| `scripts/desktop-session-start` | `~/.local/bin/dotfiles-desktop-start`     |
| `scripts/waybar-brightness`     | `~/.local/bin/dotfiles-waybar-brightness` |
| `scripts/hyprdash`              | `~/.local/bin/hyprdash`                   |

A symlink is a pointer, not a copy. `~/.config/waybar` *is* the directory
`~/dotfiles/config/.config/waybar`. There is only one copy of every file, so
there is nothing to sync back and forth.

Files in the `COPIES` array (`mimeapps.list`, `kdeglobals`, and the qt6ct files) are
copied once instead, because apps rewrite them. Later changes to them in `$HOME` do
not reach the repository by themselves.

Files in the `MERGES` array (`.claude/settings.json`) are added to the app's own
settings file. Only settings that are missing are added; the rest of the file stays
as it is.

`install.sh` is idempotent: it skips links that are already correct, and it
never overwrites a real file — it moves it to a timestamped backup first. It never
uses sudo or installs packages. `./install.sh --desktop-only` links only the desktop
configs and helper scripts, and leaves shell and other dotfiles alone.

## Desktop session

- **Waybar** for the rounded top status bar, workspaces, clock, tray, audio,
  Bluetooth, battery, brightness, and compact CPU/RAM readings.
- **NetworkManager applet** for the Wi-Fi connection status and connection menu
  in Waybar's system tray.
- **btop** for full CPU, memory, process, and network graphs, opened from the
  CPU or RAM indicator in Waybar.
- **Hyprshot** for screenshots: Print selects a region, Super+Print captures
  the monitor, and Ctrl+Print captures the active window. Captures save under
  `~/Pictures/Screenshots` and copy to the clipboard.
- **Rofi** for the centered application and command launcher.
- **nwg-dock-hyprland** for the bottom application dock, hidden until the
  pointer reaches the bottom edge.
- **Mako** for notifications.
- **Hypridle + Hyprlock** for idle handling and the blurred lock screen.
- **Ghostty + Zellij** for the terminal and multiplexer, using the shared
  Modus graphite, silver, and lavender palette.
- **awww** for wallpaper rendering.
- **HyprDash** for a terminal dashboard, opened with `hyprdash`.
- **SDDM** with the MacTahoe theme for the login screen.

[Modus](https://github.com/S4NKALP/Modus) supplies the shared dark Material
palette, glass opacity tiers, and 8/12/16/20 px radius scale. The desktop keeps its
Apple-style top bar, Spotlight launcher, and auto-hidden dock, with a 50% Waybar
panel, 35% dock, 60% launcher and notification surfaces, lavender selected states,
silver outlines, and SF Pro Rounded typography. Hyprland blur is limited to the
Waybar, dock, notification, and launcher layers; application windows stay opaque
for text clarity.

The starter at `~/.local/bin/dotfiles-desktop-start` launches each component
independently and logs startup details to
`~/.cache/dotfiles-desktop-session.log`. If one optional program is missing,
the other components still start.

**Wallpaper:** awww remembers the last wallpaper you set, for example with
`awww img ~/Pictures/photo.jpg`. If there is none yet, as on a new machine, the
starter shows the default one from `scripts/install-themes.sh`. Set
`DOTFILES_WALLPAPER` to an image path in the session environment to always load
that image instead.

**Lid and sleep:** closing the lid locks the session and turns the screen off; the
machine never suspends. To allow suspending, delete
`/etc/systemd/logind.conf.d/99-never-suspend.conf` and
`/etc/systemd/sleep.conf.d/99-never-suspend.conf`, then restart.

**Sandboxed apps:** the launchers for the browsers, mpv, imv, SongRec, Spotify,
Vesktop and VSCodium start the app inside Firejail. Run
`scripts/install-sandboxed-launchers.sh` again if an update changes one of them.
Starting an app from a terminal does not use the sandbox.

## Packages

The lists in `packages/` contain the explicitly installed packages. Regenerate them
after installing or removing something, then commit the result:

```bash
~/dotfiles/scripts/export-packages.sh
```

`pacman.txt` and `aur.txt` are installed on every machine. `hardware.txt` is only for
reference: `install-packages.sh` picks the microcode and driver for the machine it
runs on.

The themes, the wallpaper and `fetch` are downloaded from their own projects, at the
exact versions written at the top of `scripts/install-themes.sh`.

## Adding a new configuration

1. Move the existing config into the repository:

   ```bash
   mv ~/.config/foo ~/dotfiles/config/.config/foo
   ```

2. Add a line for it to the `MAPPINGS` array in `install.sh`, then run the script:

   ```bash
   # "config/.config/foo|.config/foo"
   ./install.sh
   ```

3. Commit the change (see below).

## Updating and pushing changes

Because `$HOME` points into the repository, normal edits are already changes
in the repo.

```bash
cd ~/dotfiles
git status
git add -A
git commit -m "hypr: adjust gaps"
git push
```

Check what you are about to commit — never commit secrets:

```bash
git diff --cached
```

## Restoring backups

Every run of `install.sh` stores the files it replaces or changes under:

```text
~/.dotfiles-backup/<timestamp>/
```

The directory mirrors your home layout. To restore something, move the symlink
out of the way, then copy the backup back:

```bash
ls ~/.dotfiles-backup/
mv ~/.config/waybar ~/.config/waybar.current   # keep the symlink target safe
cp -a ~/.dotfiles-backup/<timestamp>/.config/waybar ~/.config/waybar
```

`scripts/install-system.sh` keeps the system files it replaces in
`/var/backups/dotfiles/<timestamp>/`.

## Secrets

`git/.gitconfig` is listed in `.gitignore` and is **never tracked**. Keep
`user.email`, credential helpers, tokens and signing keys there. The tracked
`git/.gitconfig.example` is a safe template.

Do not put API keys, passwords or tokens in any tracked file. If a secret is
committed, rotate it immediately — removing it from a later commit does not
remove it from history.

## Troubleshooting

- **Something is missing after the setup:** run `./bootstrap.sh` again. It skips
  what is already done and lists anything that still fails.
- **A config is not applied:** `./install.sh --dry-run` shows the state of every
  link without changing anything. `./install.sh` repairs links that are missing or
  point elsewhere, without touching correct ones.
- **The bar, dock or wallpaper did not start:** look in
  `~/.cache/dotfiles-desktop-session.log`.
