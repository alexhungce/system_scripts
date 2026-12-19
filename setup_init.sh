#!/bin/bash
set -euo pipefail

# Helper Functions
log() {
	echo -e "\033[1;32m[SETUP] $1\033[0m"
}

warn() {
	echo -e "\033[1;33m[WARNING] $1\033[0m"
}

setup_src_dir() {
	local src_dir="$HOME/$SOURCE_DIRECTORY"
	local dev_dir="$HOME/develop"

	log "Setting up real dir 'develop', symlink 'src' -> 'develop'"

	# Already applied?
	if [ -L "$src_dir" ]; then
		if [ "$(readlink "$src_dir")" = "develop" ]; then
			log "Symlink already applied."
		else
			warn "'$src_dir' is a symlink to '$(readlink "$src_dir")', not 'develop'. Skipping."
		fi
		return
	fi

	# src exists as a real directory -> rename to develop
	if [ -d "$src_dir" ]; then
		if [ -e "$dev_dir" ]; then
			warn "Both '$src_dir' and '$dev_dir' exist. Cannot rename automatically."
			return 1
		fi
		log "Renaming '$src_dir' -> '$dev_dir'"
		mv "$src_dir" "$dev_dir"
	else
		log "Creating '$dev_dir'"
		mkdir -p "$dev_dir"
	fi

	log "Creating symlink '$src_dir' -> 'develop'"
	ln -s develop "$src_dir"
}

is_desktop() {
	dpkg -l | grep ubuntu-desktop > /dev/null
}

is_gnome() {
	dpkg -l | grep gnome-shell > /dev/null
}

is_kde() {
	dpkg -l | grep plasma-desktop > /dev/null
}

is_chassis_desktop() {
	# Check chassis type (3=Desktop, 4=Low Profile Desktop, 6=Mini Tower, 7=Tower, 13=All in One, 35=Mini PC)
	if [ -f /sys/class/dmi/id/chassis_type ]; then
		case $(cat /sys/class/dmi/id/chassis_type) in
			3|4|6|7|13|35) return 0 ;;
		esac
	fi
	return 1
}

update_sources() {
	log "Updating APT sources..."

	local source_file="/etc/apt/sources.list.d/ubuntu.sources"
	if [ -f "$source_file" ]; then
		sudo sed -i 's/\(ca\.\)\?archive\.ubuntu\.com/mirror.it.ubc.ca/g' "$source_file"

		if ! grep -q "deb-src" "$source_file"; then
			sudo sed -i 's/deb/deb deb-src/g' "$source_file"
		fi
	else
		warn "$source_file not found. Skipping source modification."
	fi

	sudo apt update && sudo apt -y upgrade
}

cleanup_system() {
	log "Removing unused packages..."

	sudo apt purge -y chromium-browser rhythmbox transmission-common aisleriot \
			gnome-mahjongg gnome-mines gnome-sudoku totem
	sudo apt -y autoremove
}

# Installation Functions
install_chrome() {
	if ! command -v google-chrome > /dev/null; then
		log "Installing Google Chrome..."
		local deb_file="/tmp/google-chrome-stable_current_amd64.deb"
		wget -O "$deb_file" https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb
		sudo apt install -y "$deb_file"
		rm "$deb_file"
	else
		log "Google Chrome is already installed."
	fi
}

install_brave() {
	if ! command -v brave-browser > /dev/null; then
		log "Installing Brave Browser..."
		sudo curl -fsSLo /usr/share/keyrings/brave-browser-archive-keyring.gpg \
			https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg
		sudo curl -fsSLo /etc/apt/sources.list.d/brave-browser-release.sources \
			https://brave-browser-apt-release.s3.brave.com/brave-browser.sources
		sudo apt update
		sudo apt install -y brave-browser
	else
		log "Brave Browser is already installed."
	fi
}

install_dropbox() {
	local service_dir="$HOME/.config/systemd/user"

	if [ ! -x "$HOME/.dropbox-dist/dropboxd" ]; then
		log "Installing Dropbox daemon..."
		curl -fsSL "https://www.dropbox.com/download?plat=lnx.x86_64" | tar xzf - -C "$HOME"
	else
		log "Dropbox daemon is already installed."
	fi

	if [ ! -x "$HOME/bin/dropbox" ]; then
		log "Installing Dropbox CLI..."
		mkdir -p "$HOME/bin"
		curl -fsSL -o "$HOME/bin/dropbox" "https://www.dropbox.com/download?dl=packages/dropbox.py"
		chmod +x "$HOME/bin/dropbox"
	else
		log "Dropbox CLI is already installed."
	fi

	log "Installing Dropbox systemd user service..."
	mkdir -p "$service_dir"
	cat > "$service_dir/dropbox.service" <<-'EOF'
		[Unit]
		Description=Dropbox Daemon
		After=network-online.target graphical-session.target
		PartOf=graphical-session.target

		[Service]
		ExecStart=%h/.dropbox-dist/dropboxd
		Restart=on-failure

		[Install]
		WantedBy=graphical-session.target
	EOF

	# Dropbox may recreate its autostart entry after linking, duplicating the service
	rm -f "$HOME/.config/autostart/dropbox.desktop"

	if systemctl --user show-environment > /dev/null 2>&1; then
		systemctl --user daemon-reload
		systemctl --user enable --now dropbox.service

		log "Dropbox needs to be linked: open the URL shown by 'journalctl --user -u dropbox'"
		log "in a browser, sign in, and wait for ~/Dropbox to sync."
		log "After linking, remove ~/.config/autostart/dropbox.desktop if Dropbox created it."
	else
		warn "No systemd user session; Dropbox service not enabled."
		warn "Link with '~/.dropbox-dist/dropboxd', then enable dropbox.service."
	fi
}

install_ghostty() {
	if ! command -v ghostty > /dev/null; then
		log "Installing Ghostty Terminal..."
		curl -fsSL https://raw.githubusercontent.com/mkasberg/ghostty-ubuntu/HEAD/install.sh | sudo bash

		local source_file="com.mitchellh.ghostty.desktop"
		if [ -f "/usr/share/applications/$source_file" ]; then
			mkdir -p ~/.local/share/applications/
			cp "/usr/share/applications/$source_file" ~/.local/share/applications/
			sed -i 's/Icon=com.mitchellh.ghostty/Icon=utilities-terminal/' ~/.local/share/applications/"$source_file"

			# Refresh the desktop database so GNOME sees the change immediately
			update-desktop-database ~/.local/share/applications/
		else
			warn "Ghostty desktop file not found. Skipping icon customization."
		fi
	else
		log "Ghostty Terminal is already installed."
	fi
}

install_kitty() {
	if ! command -v kitty > /dev/null; then
		log "Installing Kitty Terminal..."
		curl -L https://sw.kovidgoyal.net/kitty/installer.sh | sh /dev/stdin

		# Desktop integration on Linux (official method on https://sw.kovidgoyal.net/kitty/binary/)
		# Create symbolic links to add kitty and kitten to PATH
		mkdir -p ~/.local/bin
		ln -sf ~/.local/kitty.app/bin/kitty ~/.local/kitty.app/bin/kitten ~/.local/bin/

		# Place the kitty.desktop file somewhere it can be found by the OS
		mkdir -p ~/.local/share/applications/
		cp ~/.local/kitty.app/share/applications/kitty.desktop ~/.local/share/applications/
		cp ~/.local/kitty.app/share/applications/kitty-open.desktop ~/.local/share/applications/

		# Update the paths to the kitty and its icon in the kitty.desktop file(s)
		# more icons can be found @ https://sw.kovidgoyal.net/kitty/faq/
		sed -i "s|Icon=kitty|Icon=$HOME/.local/kitty.app/share/icons/hicolor/256x256/apps/kitty.png|g" ~/.local/share/applications/kitty*.desktop
		sed -i "s|Exec=kitty|Exec=$HOME/.local/kitty.app/bin/kitty|g" ~/.local/share/applications/kitty*.desktop

		update-desktop-database ~/.local/share/applications/
	else
		log "Kitty Terminal is already installed."
	fi

	# set kitty as default terminal emulator
	echo "kitty.desktop" > ~/.config/ubuntu-xdg-terminals.list
}

install_generic_packages () {
	log "Installing generic packages..."

	sudo apt install -y acpi \
			    avahi-daemon \
			    bat \
			    btop \
			    codespell \
			    crudini \
			    curl \
			    fd-find \
			    fzf \
			    git \
			    git-email \
			    git-lfs \
			    gitk \
			    glow \
			    htop \
			    iw \
			    lm-sensors \
			    libfuse-dev \
			    libyaml-perl \
			    nvme-cli \
			    nvtop \
			    openssh-server \
			    openconnect \
			    p7zip-full \
			    pastebinit \
			    perl-modules \
			    plocate \
			    pipx \
			    python3-git \
			    python3-github \
			    python3-gpg \
			    python3-ply \
			    python3-q-text-as-data \
			    python3-virtualenv \
			    radeontop \
			    screen \
			    shellcheck \
			    sshfs \
			    sshpass \
			    tree \
			    unifdef \
			    unp \
			    vim

	# install python packages
	pipx install pwclient

	# install vpn-slice
	if ! command -v vpn-slice > /dev/null; then
		sudo pipx install vpn-slice
		sudo cp /root/.local/share/pipx/venvs/vpn-slice/bin/vpn-slice /usr/bin/vpn-slice
	else
		log "vpn-slice is already installed."
	fi

	# install uv
	curl -LsSf https://astral.sh/uv/install.sh | sh
}

install_desktop_packages () {
	log "Installing desktop packages..."

	sudo apt install -y chewing-editor \
			    ddcutil \
			    drm-info \
			    fcitx5 \
			    fcitx5-chinese-addons \
			    fcitx5-chewing \
			    fonts-jetbrains-mono \
			    gpaste-2 \
			    linux-tools-generic \
			    linux-tools-`uname -r` \
			    meld \
			    mpv \
			    powertop \
			    remmina \
			    thunderbird \
			    vlc \
			    wl-clipboard \
			    zim

	# install snap packages
	sudo snap install multipass

	# cd to /tmp for downloads and installations
	pushd /tmp
	install_ghostty
	install_kitty
	install_chrome
	install_brave
	install_dropbox
	popd
}

install_docker() {
	log "Installing Docker..."

	sudo apt install -y docker.io
	if ! groups "$USER" | grep docker > /dev/null; then
		sudo usermod -aG docker "$USER"
	fi
}

install_build_packages() {
	log "Installing build packages..."

	# install packages for linux kernel
	sudo apt -y install b4 \
			    bison \
			    build-essential \
			    ccache \
			    clang  \
			    debhelper-compat \
			    fakeroot \
			    flex \
			    gawk \
			    lcov \
			    lld  \
			    llvm \
			    libelf-dev \
			    libncurses5-dev \
			    libssl-dev
}

install_kworkflow() {
	if command -v kw > /dev/null; then
		log "kworkflow is already installed."
		return
	fi

	log "Installing kworkflow..."
	local kw_dir="$HOME/$SOURCE_DIRECTORY/kworkflow"

	if [ ! -d "$kw_dir" ]; then
		git clone https://github.com/kworkflow/kworkflow.git "$kw_dir"
	fi

	pushd "$kw_dir" > /dev/null || exit 1
	git checkout master
	./setup.sh -i -f
	popd > /dev/null || exit 1
}

install_packages () {
	install_generic_packages

	if is_desktop ; then
		install_desktop_packages
	else
		install_docker
	fi

	# setup build environments
	install_build_packages
}

configure_gnome () {
	log "Configuring GNOME..."

	# install applications for Gnome DE
	sudo apt install -y deluge \
			    gnome-shell-extension-manager \
			    gnome-shell-extensions \
			    gnome-tweaks \
			    gnome-weather \
			    network-manager-openvpn-gnome \
			    numix-gtk-theme \
			    numix-icon-theme-circle \
			    simple-scan \
			    ubuntu-restricted-addons \
			    usb-creator-gtk

	# disable natural scrolling
	if [ "$(gsettings get org.gnome.desktop.peripherals.touchpad natural-scroll)" != "false" ]; then
		gsettings set org.gnome.desktop.peripherals.touchpad natural-scroll false
	fi

	# enable middle-click paste
	if [ "$(gsettings get org.gnome.desktop.interface gtk-enable-primary-paste)" != "true" ]; then
		gsettings set org.gnome.desktop.interface gtk-enable-primary-paste true
	fi

	# set tap-button-map - one finger = left click, two finger = right click, three finger = middle click
	if [ "$(gsettings get org.gnome.desktop.peripherals.touchpad tap-button-map)" != "'lrm'" ]; then
		gsettings set org.gnome.desktop.peripherals.touchpad tap-button-map lrm
	fi

	# hide desktop icons
	if gsettings list-schemas | grep "org.gnome.shell.extensions.ding" > /dev/null; then
		gsettings set org.gnome.shell.extensions.ding show-home false
		gsettings set org.gnome.shell.extensions.ding show-trash false
	fi

	# hide dock icons
	if gsettings list-schemas | grep "org.gnome.shell.extensions.dash-to-dock" > /dev/null; then
		gsettings set org.gnome.shell.extensions.dash-to-dock show-trash false
		gsettings set org.gnome.shell.extensions.dash-to-dock show-mounts false
	fi
}

configure_kde () {
	log "Configuring KDE..."

	# install applications for KDE DE
	sudo apt install -y kubuntu-restricted-addons \
			    qbittorrent \
			    skanlite \
			    yakuake
}

configure_system () {
	log "Applying system configs..."

	# disable crash report / apport
	sudo rm -f /var/crash/*
	sudo sed -i -e s/^enabled\=1$/enabled\=0/ /etc/default/apport

	# blacklist webcam for security
	if ! grep -q "blacklist uvcvideo" /etc/modprobe.d/blacklist.conf; then
		echo "blacklist uvcvideo" | sudo tee -a /etc/modprobe.d/blacklist.conf
	fi

	# prevent sudo from echoing '*' while reading the password
	if [ ! -f /etc/sudoers.d/pwfeedback ]; then
		echo "Defaults !pwfeedback" | sudo tee /etc/sudoers.d/pwfeedback
		sudo chmod 0440 /etc/sudoers.d/pwfeedback
	fi

	# desktop only below
	if ! is_desktop; then
		return
	fi

	if is_chassis_desktop; then
		echo "options btusb enable_autosuspend=n" | sudo tee /etc/modprobe.d/btusb-autosuspend.conf
		sudo update-initramfs -u
	fi

	# create "Shared" and "tmp" directories
	mkdir -p "$HOME/Shared" "$HOME/tmp"

	if is_gnome; then
		configure_gnome
	fi

	if is_kde; then
		configure_kde
	fi

}

setup_git_repos() {
	log "Setting up Git Repositories..."

	mkdir -p "$HOME/$SOURCE_DIRECTORY/$PERSONAL_DIRECTORY"
	cd "$HOME/$SOURCE_DIRECTORY/$PERSONAL_DIRECTORY" || exit 1

	if [ ! -d "source_scripts" ]; then
		git clone https://github.com/alexhungce/source_scripts.git
	else
		log "source_scripts already exists."
	fi

	if [ ! -d "system_scripts" ]; then
		git clone https://github.com/alexhungce/system_scripts.git
	else
		log "system_scripts already exists."
	fi
}

setup_dev() {
	log "Setting up Development Environment..."

	echo "fs.inotify.max_user_watches = 524288" | sudo tee /etc/sysctl.d/60-inotify.conf
	sudo sysctl -p /etc/sysctl.d/60-inotify.conf

	# Configure ccache
	ccache -M 50G
	ccache --set-config=sloppiness=include_file_mtime,include_file_ctime	# clear with "ccache -c"
	ccache --set-config=compression=true
	ccache --set-config=compression_level=1

	install_kworkflow
}

# assign default directories if there aren't any
SOURCE_DIRECTORY=${1:-'src'}
PERSONAL_DIRECTORY='personal'

# workaround Crowdstrike restriction on 'src' directory
setup_src_dir

# update source list and source code list
update_sources

# install packages based on system configs
install_packages

# remove pre-installed applications
cleanup_system

# configuration based on desktop
configure_system

# download source code
setup_git_repos

# setup for development environment
setup_dev

log "Setup Complete!"
