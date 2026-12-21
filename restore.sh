#!/bin/bash
set -euo pipefail

BACKUP_DIR="backup"
DOT_FILE="dot"
CONFIG_FILE="config"
DEST_DIR=$HOME

VSCODE_BACKUP="$DOT_FILE/vscode"
VSCODE_DEST="$HOME/.config/Code/User"

BACKUP_DIR_SNAP_LIST=( thunderbird )
BACKUP_FILE_LIST=( msmtprc pwclientrc gnupg ssh vim vimrc lnxpromote )
BACKUP_CONFIG_DIR_LIST=( ghostty kitty mpv zim )

# Helper functions
log() {
    echo -e "\033[1;32m[RESTORE] $1\033[0m"
}

warn() {
    echo -e "\033[1;33m[WARNING] $1\033[0m"
}

cd "$HOME/$BACKUP_DIR" || exit

log "extracting archives..."
if [ -e "mozilla.tar.gz" ]; then
	if pgrep -x firefox >/dev/null 2>&1; then
		warn "Firefox appears to be running; close it before restoring for best results."
	fi
	log "restoring Mozilla config..."
	tar -xf "mozilla.tar.gz" -C "$DEST_DIR"
	rm -f "$DEST_DIR/.mozilla/firefox"/*/{lock,.parentlock}
fi

for dir in "${BACKUP_DIR_SNAP_LIST[@]}"
do
	[ -e "${dir}.tar.gz" ] && tar -xf "${dir}.tar.gz" -C "$DEST_DIR/"
done

if [ -e "brave.tar.gz" ]; then
	if pgrep -x brave >/dev/null 2>&1; then
		warn "Brave Browser appears to be running; close it before restoring for best results."
	fi
	log "restoring Brave Browser config..."
	tar -xf "brave.tar.gz" -C "$DEST_DIR"
	rm -f "$DEST_DIR/.config/BraveSoftware/Brave-Browser"/Singleton*
fi

log "copying dot files..."
tar -xf "$DOT_FILE.tar.gz"

for file in "${BACKUP_FILE_LIST[@]}"
do
	[ -f "$DOT_FILE/.${file}" ] && cp -f "$DOT_FILE/.${file}" "$DEST_DIR"
	[ -d "$DOT_FILE/.${file}" ] && cp -r "$DOT_FILE/.${file}" "$DEST_DIR"
done

for dir in "${BACKUP_CONFIG_DIR_LIST[@]}"
do
        [ -d "$DOT_FILE/.config/${dir}" ] && cp -f -r "$DOT_FILE/.config/${dir}" "$DEST_DIR/.config"
done

log "restoring .gitconfig to respective directories..."
mkdir -p "$HOME/src/amd" "$HOME/src/personal"
if [ -e "$DOT_FILE/gitconfig/.gitconfig" ]; then
	cp -fp "$DOT_FILE/gitconfig/.gitconfig" "$HOME/"
	log " Restored ~/.gitconfig"
fi

if [ -e "$DOT_FILE/gitconfig/.gitconfig_amd" ]; then
	cp -fp "$DOT_FILE/gitconfig/.gitconfig_amd" "$HOME/src/amd/.gitconfig"
	log " Restored src/amd/.gitconfig"
fi

if [ -e "$DOT_FILE/gitconfig/.gitconfig_personal" ]; then
	cp -fp "$DOT_FILE/gitconfig/.gitconfig_personal" "$HOME/src/personal/.gitconfig"
	log " Restored src/personal/.gitconfig"
fi

log "restoring VSCode config files..."
if [ -d "$VSCODE_BACKUP" ]; then
	mkdir -p "$VSCODE_DEST/snippets"

	[ -f "$VSCODE_BACKUP/settings.json" ] && cp -fp "$VSCODE_BACKUP/settings.json" "$VSCODE_DEST/"
	[ -f "$VSCODE_BACKUP/keybindings.json" ] && cp -fp "$VSCODE_BACKUP/keybindings.json" "$VSCODE_DEST/"

	if [ -d "$VSCODE_BACKUP/snippets" ]; then
		cp -rfp "$VSCODE_BACKUP/snippets/." "$VSCODE_DEST/snippets/"
	fi
fi

rm -rf "$DOT_FILE"

log "copying config files..."
tar -xf "$CONFIG_FILE.tar.gz"

rm -rf "$CONFIG_FILE"

log "Restore completed successfully"
