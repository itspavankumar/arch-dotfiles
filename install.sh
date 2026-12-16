#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Interactive Arch Linux & Hyprland Installer
# Supports both Arch Live ISO (pacstrap + arch-chroot) and Post-Install mode.
# ==============================================================================

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$SCRIPT_DIR/dotfiles/.config"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m'

info()  { printf "${BLUE}[INFO]${NC} %s\n" "$*"; }
ok()    { printf "${GREEN}[OK]${NC} %s\n" "$*"; }
warn()  { printf "${YELLOW}[WARN]${NC} %s\n" "$*"; }
err()   { printf "${RED}[ERR]${NC} %s\n" "$*" >&2; }

ask_yn() {
    local prompt="$1"
    local default="${2:-Y}"
    local hint reply
    if [[ "$default" == "Y" ]]; then
        hint="Y/n"
    else
        hint="y/N"
    fi
    while true; do
        read -rp "$(printf "${BOLD}%s [%s]: ${NC}" "$prompt" "$hint")" reply
        reply="${reply:-$default}"
        case "$reply" in
            [Yy]|[Yy][Ee][Ss]) return 0 ;;
            [Nn]|[Nn][Oo])     return 1 ;;
            *) echo "Please answer y or n." ;;
        esac
    done
}

prompt_val() {
    local prompt="$1"
    local default="$2"
    local reply
    read -rp "$(printf "${BOLD}%s [%s]: ${NC}" "$prompt" "$default")" reply
    printf "%s" "${reply:-$default}"
}

prompt_password() {
    local prompt="$1"
    local p1 p2
    while true; do
        read -rsp "$(printf "${BOLD}%s: ${NC}" "$prompt")" p1
        echo
        if [[ -z "$p1" ]]; then
            warn "Password cannot be empty."
            continue
        fi
        read -rsp "$(printf "${BOLD}Confirm %s: ${NC}" "$prompt")" p2
        echo
        if [[ "$p1" == "$p2" ]]; then
            printf "%s" "$p1"
            return 0
        fi
        warn "Passwords do not match. Try again."
    done
}

# ==============================================================================
# Package Groups
# ==============================================================================

PKGS_BASE=(
    base base-devel linux linux-firmware
    grub efibootmgr dosfstools gptfdisk
    networkmanager zram-generator sof-firmware
    git vim github-cli ex-vi-compat
)

PKGS_HYPRLAND=(
    hyprland kitty rofi awww
    xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    polkit-gnome wl-clipboard cliphist
    brightnessctl playerctl
    qt5-wayland qt6-wayland gtk4-layer-shell
    nwg-look sassc
    noto-fonts noto-fonts-cjk noto-fonts-emoji ttf-jetbrains-mono-nerd
)

PKGS_AUDIO_BT=(
    pipewire-alsa pipewire-jack pipewire-pulse wireplumber pavucontrol
    bluez bluez-utils blueman power-profiles-daemon
)

PKGS_GRAPHICS=(
    vulkan-intel vulkan-tools intel-media-driver mesa-utils
)

PKGS_UTILS=(
    nautilus nautilus-python sushi file-roller
    ffmpegthumbnailer webp-pixbuf-loader gvfs-mtp
    7zip unzip zip btop fastfetch imagemagick mpv gst-libav
)

PKGS_DEV=(
    rustup iverilog android-tools android-udev tk dpkg
)

PKGS_AUR=(
    zen-browser-bin
    vscodium-bin
    ventoy-bin
    wordcraft-bin
    actions-for-nautilus-git
    nautilus-admin-gtk4
    nautilus-checksums
    simple-mtpfs
)

# ==============================================================================
# Interactive Package Selection
# ==============================================================================

select_packages() {
    SELECTED_PACMAN=()
    SELECTED_AUR=()
    INSTALL_HYPRLAND=false
    INSTALL_AUDIO_BT=false
    INSTALL_GRAPHICS=false
    INSTALL_UTILS=false
    INSTALL_DEV=false
    INSTALL_AUR=false
    INSTALL_DOTFILES=false

    echo
    info "Select package groups to install:"

    if [[ "$MODE" == "live" ]]; then
        SELECTED_PACMAN+=("${PKGS_BASE[@]}")
        ok "Base system packages included automatically for Live ISO install."
    else
        if ask_yn "Install Base & System tools (git, vim, github-cli, networkmanager, zram-generator, etc.)?" "Y"; then
            SELECTED_PACMAN+=("${PKGS_BASE[@]}")
        fi
    fi

    if ask_yn "Install Hyprland & Desktop environment (hyprland, kitty, rofi, awww, portals, fonts)?" "Y"; then
        SELECTED_PACMAN+=("${PKGS_HYPRLAND[@]}")
        INSTALL_HYPRLAND=true
    fi

    if ask_yn "Install Audio & Bluetooth (pipewire, wireplumber, pavucontrol, bluez, blueman, power-profiles)?" "Y"; then
        SELECTED_PACMAN+=("${PKGS_AUDIO_BT[@]}")
        INSTALL_AUDIO_BT=true
    fi

    if ask_yn "Install Intel Graphics & Vulkan drivers (vulkan-intel, intel-media-driver, mesa-utils)?" "Y"; then
        SELECTED_PACMAN+=("${PKGS_GRAPHICS[@]}")
        INSTALL_GRAPHICS=true
    fi

    if ask_yn "Install File Manager & Utilities (nautilus, btop, fastfetch, mpv, 7zip, gvfs-mtp)?" "Y"; then
        SELECTED_PACMAN+=("${PKGS_UTILS[@]}")
        INSTALL_UTILS=true
    fi

    if ask_yn "Install Dev & Extra Tools (rustup, iverilog, android-tools, tk, dpkg)?" "Y"; then
        SELECTED_PACMAN+=("${PKGS_DEV[@]}")
        INSTALL_DEV=true
    fi

    if ask_yn "Install AUR packages via yay (zen-browser-bin, vscodium-bin, ventoy-bin, wordcraft-bin, nautilus plugins)?" "Y"; then
        INSTALL_AUR=true
        for pkg in "${PKGS_AUR[@]}"; do
            if ask_yn "  -> Include AUR package: $pkg?" "Y"; then
                SELECTED_AUR+=("$pkg")
            fi
        done
    fi

    if [[ -d "$DOTFILES_DIR" ]]; then
        if ask_yn "Restore dotfiles (hypr, kitty, rofi, btop, nwg-look) to ~/.config/?" "Y"; then
            INSTALL_DOTFILES=true
        fi
    fi
}

# ==============================================================================
# Helper: Copy Dotfiles
# ==============================================================================

deploy_dotfiles() {
    local target_home="$1"
    local target_user="$2"
    local target_cfg="$target_home/.config"
    local backup_dir="$target_home/.config-backup-$(date +%Y%m%d-%H%M%S)"

    mkdir -p "$target_cfg"
    for dir in "$DOTFILES_DIR"/*; do
        [[ -d "$dir" ]] || continue
        local name
        name="$(basename "$dir")"
        if [[ -e "$target_cfg/$name" ]]; then
            mkdir -p "$backup_dir"
            mv "$target_cfg/$name" "$backup_dir/$name"
            warn "Backed up existing $target_cfg/$name -> $backup_dir/$name"
        fi
        cp -r "$dir" "$target_cfg/$name"
    done
    chown -R "$target_user:$target_user" "$target_cfg"
    ok "Dotfiles deployed to $target_cfg"
}

# ==============================================================================
# Live ISO Mode
# ==============================================================================

setup_disks_interactive() {
    if mountpoint -q /mnt; then
        ok "/mnt is already mounted."
        lsblk -f
        if ! ask_yn "Use existing /mnt mount layout?" "Y"; then
            err "Please unmount /mnt manually and re-run this script."
            exit 1
        fi
        return 0
    fi

    warn "/mnt is not mounted yet."
    lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
    echo
    if ! ask_yn "Would you like to partition/format/mount disks interactively now?" "Y"; then
        info "Mount your root partition to /mnt (and EFI to /mnt/boot), then re-run ./install.sh."
        exit 0
    fi

    local disk
    disk=$(prompt_val "Enter target disk for cfdisk (e.g. /dev/nvme0n1 or /dev/sda, or 'skip')" "skip")
    if [[ "$disk" != "skip" ]]; then
        if [[ ! -b "$disk" ]]; then
            err "Block device $disk does not exist."
            exit 1
        fi
        cfdisk "$disk"
        lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS
    fi

    local root_part efi_part
    root_part=$(prompt_val "Enter ROOT partition (e.g. /dev/nvme0n1p2)" "")
    if [[ ! -b "$root_part" ]]; then
        err "Invalid root partition: $root_part"
        exit 1
    fi
    if ask_yn "Format $root_part as ext4? (DESTROYS DATA on $root_part)" "N"; then
        mkfs.ext4 -F "$root_part"
    fi
    mount "$root_part" /mnt

    efi_part=$(prompt_val "Enter EFI System Partition (e.g. /dev/nvme0n1p1)" "")
    if [[ ! -b "$efi_part" ]]; then
        err "Invalid EFI partition: $efi_part"
        exit 1
    fi
    if ask_yn "Format $efi_part as FAT32? (Only do this for a fresh EFI partition, NOT if dual-booting!)" "N"; then
        mkfs.fat -F32 "$efi_part"
    fi
    mkdir -p /mnt/boot
    mount "$efi_part" /mnt/boot
    ok "Mounted $root_part -> /mnt and $efi_part -> /mnt/boot"
}

run_live_mode() {
    if [[ $EUID -ne 0 ]]; then
        err "Live ISO mode must be run as root."
        exit 1
    fi

    info "Checking internet connectivity..."
    if ! ping -c 1 -W 3 archlinux.org >/dev/null 2>&1; then
        warn "No internet connection detected. Connect using 'iwctl' first, then re-run."
        exit 1
    fi
    ok "Internet connection verified."

    setup_disks_interactive

    echo
    info "System Configuration:"
    local hostname username timezone locale ucode use_zram install_grub
    hostname=$(prompt_val "Hostname" "archlinux")
    username=$(prompt_val "Username" "pavan")
    local user_pass root_pass
    user_pass=$(prompt_password "Password for $username")
    if ask_yn "Use the same password for root?" "Y"; then
        root_pass="$user_pass"
    else
        root_pass=$(prompt_password "Password for root")
    fi

    while true; do
        timezone=$(prompt_val "Timezone" "Asia/Kolkata")
        if [[ -f "/usr/share/zoneinfo/$timezone" ]]; then
            break
        fi
        warn "Timezone /usr/share/zoneinfo/$timezone not found."
    done

    locale=$(prompt_val "Locale" "en_US.UTF-8")

    # Auto-detect CPU microcode
    local default_ucode="intel-ucode"
    if grep -qi "AuthenticAMD" /proc/cpuinfo 2>/dev/null; then
        default_ucode="amd-ucode"
    fi
    ucode=$(prompt_val "CPU microcode package (intel-ucode / amd-ucode / none)" "$default_ucode")

    use_zram=false
    if ask_yn "Configure zram swap (zram-generator: ram / 4, zstd)?" "Y"; then
        use_zram=true
    fi

    install_grub=false
    if ask_yn "Install GRUB UEFI bootloader?" "Y"; then
        install_grub=true
    fi

    select_packages

    if [[ "$ucode" != "none" ]]; then
        SELECTED_PACMAN+=("$ucode")
    fi

    echo
    info "=== Installation Summary ==="
    echo "  Hostname       : $hostname"
    echo "  Username       : $username"
    echo "  Timezone       : $timezone"
    echo "  Locale         : $locale"
    echo "  Microcode      : $ucode"
    echo "  Zram           : $use_zram"
    echo "  GRUB UEFI      : $install_grub"
    echo "  Pacman pkgs    : ${#SELECTED_PACMAN[@]} packages"
    echo "  AUR pkgs       : ${#SELECTED_AUR[@]} packages"
    echo "  Dotfiles       : $INSTALL_DOTFILES"
    echo
    if ! ask_yn "Proceed with installation?" "Y"; then
        warn "Aborted by user."
        exit 0
    fi

    timedatectl set-ntp true || true

    info "Running pacstrap to /mnt..."
    pacstrap -K /mnt "${SELECTED_PACMAN[@]}"

    info "Generating fstab..."
    genfstab -U /mnt >> /mnt/etc/fstab

    # Determine EFI mountpoint inside /mnt
    local efi_dir="/boot"
    if mountpoint -q /mnt/boot/efi; then
        efi_dir="/boot/efi"
    fi

    # Write chroot setup script
    cat > /mnt/root/chroot-setup.sh <<EOF
#!/usr/bin/env bash
set -euo pipefail

ln -sf "/usr/share/zoneinfo/$timezone" /etc/localtime
hwclock --systohc

sed -i "s/^#\(${locale} UTF-8\)/\1/" /etc/locale.gen
locale-gen
echo "LANG=${locale}" > /etc/locale.conf

echo "${hostname}" > /etc/hostname
cat > /etc/hosts <<HOSTS
127.0.0.1   localhost
::1         localhost
127.0.1.1   ${hostname}.localdomain ${hostname}
HOSTS

useradd -m -G wheel,audio,video,storage -s /bin/bash "${username}"
echo "root:${root_pass}" | chpasswd
echo "${username}:${user_pass}" | chpasswd

echo "%wheel ALL=(ALL:ALL) ALL" > /etc/sudoers.d/wheel
chmod 440 /etc/sudoers.d/wheel

systemctl enable NetworkManager.service
EOF

    if [[ "$INSTALL_AUDIO_BT" == true ]]; then
        echo "systemctl enable bluetooth.service" >> /mnt/root/chroot-setup.sh
    fi

    if [[ "$use_zram" == true ]]; then
        cat >> /mnt/root/chroot-setup.sh <<'EOF'
cat > /etc/systemd/zram-generator.conf <<ZRAM
[zram0]
zram-size = ram / 4
compression-algorithm = zstd
ZRAM
EOF
    fi

    if [[ "$install_grub" == true ]]; then
        cat >> /mnt/root/chroot-setup.sh <<EOF
grub-install --target=x86_64-efi --efi-directory="${efi_dir}" --bootloader-id=GRUB
grub-mkconfig -o /boot/grub/grub.cfg
EOF
    fi

    if [[ "$INSTALL_AUR" == true && ${#SELECTED_AUR[@]} -gt 0 ]]; then
        local aur_list
        aur_list=$(printf "%q " "${SELECTED_AUR[@]}")
        cat >> /mnt/root/chroot-setup.sh <<EOF

# Temporary NOPASSWD for AUR build
echo "${username} ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/temp-aur
chmod 440 /etc/sudoers.d/temp-aur

su - "${username}" -c '
set -e
if ! command -v yay >/dev/null 2>&1; then
    tmpdir=\$(mktemp -d)
    git clone https://aur.archlinux.org/yay-bin.git "\$tmpdir/yay-bin"
    cd "\$tmpdir/yay-bin"
    makepkg -si --noconfirm
    rm -rf "\$tmpdir"
fi
yay -S --needed --noconfirm '"${aur_list}"'
'

rm -f /etc/sudoers.d/temp-aur
EOF
    fi

    chmod +x /mnt/root/chroot-setup.sh
    info "Running chroot configuration..."
    arch-chroot /mnt /root/chroot-setup.sh
    rm -f /mnt/root/chroot-setup.sh

    if [[ "$INSTALL_DOTFILES" == true ]]; then
        deploy_dotfiles "/mnt/home/$username" "$username"
    fi

    ok "Arch Linux installation complete! You can now 'umount -R /mnt' and 'reboot'."
}

# ==============================================================================
# Post-Install Mode (Running on an already booted Arch system)
# ==============================================================================

run_post_mode() {
    if [[ $EUID -eq 0 ]]; then
        err "In Post-Install mode, run as your regular user (not root). sudo will be used when needed."
        exit 1
    fi

    select_packages

    if [[ ${#SELECTED_PACMAN[@]} -gt 0 ]]; then
        info "Installing pacman packages..."
        sudo pacman -S --needed "${SELECTED_PACMAN[@]}"
    fi

    if [[ "$INSTALL_AUR" == true && ${#SELECTED_AUR[@]} -gt 0 ]]; then
        if ! command -v yay >/dev/null 2>&1; then
            info "Installing yay-bin..."
            local tmpdir
            tmpdir=$(mktemp -d)
            git clone https://aur.archlinux.org/yay-bin.git "$tmpdir/yay-bin"
            (cd "$tmpdir/yay-bin" && makepkg -si --noconfirm)
            rm -rf "$tmpdir"
        fi
        info "Installing AUR packages..."
        yay -S --needed "${SELECTED_AUR[@]}"
    fi

    if ask_yn "Enable NetworkManager (and bluetooth if installed)?" "Y"; then
        sudo systemctl enable --now NetworkManager.service || true
        if [[ "$INSTALL_AUDIO_BT" == true ]]; then
            sudo systemctl enable --now bluetooth.service || true
        fi
    fi

    if [[ "$INSTALL_DOTFILES" == true ]]; then
        deploy_dotfiles "$HOME" "$USER"
    fi

    ok "Post-install setup complete!"
}

# ==============================================================================
# Entry Point
# ==============================================================================

echo -e "${BOLD}=== Arch Linux & Hyprland Setup ===${NC}"
if [[ -d /run/archiso ]] || grep -q "archiso" /proc/cmdline 2>/dev/null; then
    info "Arch Live ISO environment detected."
    if ask_yn "Run in Live ISO Install mode (pacstrap + arch-chroot)?" "Y"; then
        MODE="live"
        run_live_mode
    else
        MODE="post"
        run_post_mode
    fi
else
    info "Standard Arch Linux environment detected."
    if ask_yn "Run in Post-Install mode (install packages & dotfiles on current system)?" "Y"; then
        MODE="post"
        run_post_mode
    else
        MODE="live"
        run_live_mode
    fi
fi
