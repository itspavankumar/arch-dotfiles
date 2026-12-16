# Arch Linux & Hyprland Dotfiles + Interactive Installer

Interactive Arch Linux installation script and Hyprland dotfiles. Works in **both** the Arch Linux Live ISO (`pacstrap` + `arch-chroot`) and on an already-installed Arch system (post-install).

## Quick Start (Arch Live ISO)

1. Boot into the Arch Linux Live ISO and connect to Wi-Fi (if needed):
   ```bash
   iwctl
   # inside iwctl: station wlan0 connect <SSID>
   ```
2. Install `git` and clone this repo:
   ```bash
   pacman -Sy --noconfirm git
   git clone https://github.com/itspavankumar/arch-dotfiles.git
   cd arch-dotfiles
   ./install.sh
   ```
3. Follow the interactive prompts:
   - Partition/format/mount `/mnt` and `/mnt/boot` (or use your already-mounted `/mnt`).
   - Set hostname, username, passwords, timezone, locale, microcode, zram, and GRUB UEFI.
   - Choose which package groups (`Base`, `Hyprland`, `Audio & Bluetooth`, `Intel Graphics`, `Utilities`, `Dev Tools`, `AUR via yay`) and dotfiles to install.
4. Reboot when done:
   ```bash
   umount -R /mnt
   reboot
   ```

## Post-Install Mode

If you already have Arch installed and just want to install packages or restore dotfiles:
```bash
git clone https://github.com/itspavankumar/arch-dotfiles.git
cd arch-dotfiles
./install.sh
```

## Included Dotfiles (`dotfiles/.config/`)

- `hypr/` — Modular Lua Hyprland configuration (`hyprland.lua`, `config/*.lua`)
- `kitty/` — Kitty terminal config & theme
- `rofi/` — Rofi launcher config (`gruvbox-dark`)
- `btop/` — `btop` system monitor config
- `nwg-look/` — GTK look & feel settings
