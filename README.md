# dotfiles

Personal Arch Linux + Hyprland configuration, managed with Git and symlinks.

The repository is the **source of truth**. Real config files in `$HOME` are
symlinks pointing back here, so editing `~/.config/hypr/hyprland.lua` edits
`~/dotfiles/config/.config/hypr/hyprland.lua` directly.

## Repository structure

```text
dotfiles/
├── config/
│   ├── .cache/
│   │   └── nwg-dock-pinned # Ghostty, Zen, and Nemo dock pins
│   └── .config/
│       ├── nvim/          # Neovim
│       ├── hypr/          # Hyprland (hyprland.lua)
│       ├── waybar/        # Waybar (config.jsonc, style.css)
│       ├── rofi/          # Spotlight-style application launcher
│       ├── mako/          # Notification daemon styling
│       ├── nwg-dock-hyprland/ # Floating application dock
│       ├── gtk-3.0/        # Shared GTK theme, icon, cursor, and font selection
│       ├── kitty/         # Kitty terminal
│       └── zellij/        # Zellij multiplexer
├── shell/
│   ├── .bashrc
│   ├── .bashrc.legacy     # archived previous bashrc (not linked)
│   └── .zshrc
├── git/
│   ├── .gitconfig         # local/private, git-ignored
│   └── .gitconfig.example # tracked template
├── scripts/
│   ├── desktop-session-start
│   ├── install-desktop-packages.sh
│   ├── waybar-brightness
│   └── export-packages.sh # regenerate packages/pkglist.txt
├── wallpapers/
├── packages/
│   └── pkglist.txt        # pacman -Qqe output
├── install.sh
└── README.md
```

Empty config directories contain a `.gitkeep` so Git preserves them.

## How the symlinks work

| Repository path                  | Linked from            |
| -------------------------------- | ---------------------- |
| `config/.config/hypr`            | `~/.config/hypr`       |
| `config/.config/waybar`          | `~/.config/waybar`     |
| `config/.config/rofi`            | `~/.config/rofi`       |
| `config/.config/mako`            | `~/.config/mako`       |
| `config/.config/nwg-dock-hyprland` | `~/.config/nwg-dock-hyprland` |
| `config/.cache/nwg-dock-pinned`   | `~/.cache/nwg-dock-pinned` |
| `config/.config/gtk-3.0/settings.ini` | `~/.config/gtk-3.0/settings.ini` |
| `scripts/desktop-session-start`   | `~/.local/bin/dotfiles-desktop-start` |
| `scripts/waybar-brightness`       | `~/.local/bin/dotfiles-waybar-brightness` |
| `config/.config/kitty`           | `~/.config/kitty`      |
| `config/.config/nvim`            | `~/.config/nvim`       |
| `config/.config/zellij`          | `~/.config/zellij`     |
| `shell/.bashrc`                  | `~/.bashrc`            |
| `shell/.zshrc`                   | `~/.zshrc`             |
| `git/.gitconfig`                 | `~/.gitconfig`         |

A symlink is a pointer, not a copy. `~/.config/waybar` *is* the directory
`~/dotfiles/config/.config/waybar`. There is only one copy of every file, so
there is nothing to sync back and forth.

`install.sh` is idempotent: it skips links that are already correct, and it
never overwrites a real file — it moves it to a timestamped backup first.

## Liquid Glass desktop session

The desktop keeps Hyprland and the existing keybinds, terminal workflow, GTK
theme, icon theme, and cursor theme. Its user interface is provided by:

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
- **Hypridle + Hyprlock** for idle handling, suspend locking, and the blurred
  lock screen.
- **Ghostty + Zellij** for the terminal and multiplexer, using the shared
  Modus graphite, silver, and lavender palette.
- **awww** for wallpaper rendering. Wallpaper content is user-selected and is
  not copied from another desktop project.

Modus supplies the shared dark Material palette, glass opacity tiers, and
8/12/16/20 px radius scale. The desktop keeps its Apple-style top bar,
Spotlight launcher, and auto-hidden dock, with a 50% Waybar panel, 35% dock,
60% launcher and notification surfaces, lavender selected states, silver
outlines, and SF Pro Rounded typography. The MacTahoe dark GTK, icon, and
cursor themes and JetBrains Mono font are already installed, so the setup
reuses them. Nemo
keeps its existing icon view, hidden-file preference, and sidebar. Hyprland
blur is limited to the Waybar, dock, notification, and launcher layers;
application windows stay opaque for text clarity.

The old Modus checkout and its configuration are left on disk. The Hyprland
session starter no longer launches it. Run `scripts/install-desktop-packages.sh`
to ensure Hyprlock, nwg-dock-hyprland, Hyprshot, btop, and the NetworkManager
applet are installed, then run `./install.sh --desktop-only` to link only the
desktop configs and helper scripts. This mode leaves shell and other dotfiles
alone.
The starter at `~/.local/bin/dotfiles-desktop-start` launches each component
independently and logs startup details to
`~/.cache/dotfiles-desktop-session.log`. If one optional program is missing,
the other components still start.

Set `DOTFILES_WALLPAPER` to an image path in the session environment to have
the starter load it with a short fade through awww. Without that variable the
starter leaves wallpaper selection alone.

Modus is not deleted or edited. The pre-migration Hyprland, idle, Waybar, and
Ghostty files are copied to `~/.dotfiles-backup/<timestamp>-liquid-glass/`.
To roll back, restore those files to their matching paths under
`config/.config/` and log out and back in; the previous Hyprland file starts
Modus again. The package install is additive and does not remove anything.

## Fresh Arch Linux installation

1. Install Git and clone the repository:

   ```bash
   sudo pacman -S --needed git
   git clone git@github.com:aragulkumar/dotfiles.git ~/dotfiles
   ```

   (Use the HTTPS URL if SSH keys are not set up yet.)

2. Preview what will happen:

   ```bash
   cd ~/dotfiles
   ./install.sh --dry-run
   ```

3. Apply it:

   ```bash
   ./install.sh
   ```

   Existing files are backed up to `~/.dotfiles-backup/<timestamp>/`.

4. Restore your Git identity (it is intentionally not committed):

   ```bash
   cp ~/dotfiles/git/.gitconfig.example ~/dotfiles/git/.gitconfig
   $EDITOR ~/dotfiles/git/.gitconfig
   ```

5. Install packages (optional, review the list first):

   ```bash
   less ~/dotfiles/packages/pkglist.txt
   sudo pacman -S --needed - < ~/dotfiles/packages/pkglist.txt
   ```

   `install.sh` never installs packages.

   For the lock screen and dock added to this setup, run:

   ```bash
   ./scripts/install-desktop-packages.sh
   ```

6. Reload your shell:

   ```bash
   exec bash
   ```

   Log out and back in (or restart Hyprland) for Hyprland/Waybar changes.

## Adding a new configuration

1. Create the directory inside the repository, for example:

   ```bash
   mkdir -p ~/dotfiles/config/.config/rofi
   ```

2. Move the existing config in (back it up first if you want to be cautious),
   then replace the original with a symlink. Either add the mapping to
   `MAPPINGS` in `install.sh` and re-run it:

   ```bash
   # add this line to the MAPPINGS array:
   #   "config/.config/rofi|.config/rofi"
   ./install.sh
   ```

   or link manually:

   ```bash
   mv ~/.config/rofi ~/dotfiles/config/.config/rofi
   ln -s ~/dotfiles/config/.config/rofi ~/.config/rofi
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

## Packages

`packages/pkglist.txt` lists explicitly installed packages from `pacman -Qqe`.
Regenerate it after installing or removing packages:

```bash
~/dotfiles/scripts/export-packages.sh
```

The file is informational only; setup never installs anything automatically.

## Restoring backups

Every run of `install.sh` stores replaced files under:

```text
~/.dotfiles-backup/<timestamp>/
```

The directory mirrors your home layout, so to restore one file:

```bash
ls ~/.dotfiles-backup/
cp -a ~/.dotfiles-backup/20260101-120000/.config/waybar ~/.config/waybar
```

To restore everything from one backup, first remove the corresponding
symlinks, then copy the backup back:

```bash
mv ~/.config/waybar ~/.config/waybar.current   # keep the symlink target safe
cp -a ~/.dotfiles-backup/<timestamp>/.config/waybar ~/.config/waybar
```

Nothing is ever silently deleted: originals are moved, not removed.

## Secrets

`git/.gitconfig` is listed in `.gitignore` and is **never tracked**. Keep
`user.email`, credential helpers, tokens and signing keys there. The tracked
`git/.gitconfig.example` is a safe template.

Do not put API keys, passwords or tokens in any tracked file. If a secret is
committed, rotate it immediately — removing it from a later commit does not
remove it from history.

## Troubleshooting

Check every link at once:

```bash
find ~ -maxdepth 2 -type l -lname "$HOME/dotfiles/*" -printf '%p -> %l\n'
```

Find broken links pointing into the repository:

```bash
find ~/dotfiles -xtype l
```

Re-running `./install.sh` repairs links that are missing or point elsewhere,
without touching correct ones.
