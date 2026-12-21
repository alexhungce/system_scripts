#!/bin/bash
set -euo pipefail

BACKUP_DIR="backup"
DOT_FILE="dot"
CONFIG_FILE="config"

VSCODE_BACKUP="$BACKUP_DIR/$DOT_FILE/vscode"
VSCODE_CONFIG="$HOME/.config/Code/User"

MOZILLA_DIR=".mozilla"
MOZILLA_EXCLUDES=(
	"Crash Reports" "Pending Pings" "*/cache2" "*/startupCache" "*/shader-cache"
	"*/crashes" "*/datareporting" "*/minidumps" "*/saved-telemetry-pings"
	"*/gmp-*" "*/security_state" "*/storage/default/http*"
	"*/storage/temporary" "*/storage/to-be-removed" "*/lock" "*/.parentlock"
)
BACKUP_FILE_LIST=( msmtprc pwclientrc gnupg ssh vim vimrc lnxpromote )
BACKUP_CONFIG_DIR_LIST=( ghostty kitty mpv zim )
THUNDERBIRD_DIR="snap/thunderbird/common/.thunderbird"
THUNDERBIRD_EXCLUDES=(
	"Crash Reports" "Pending Pings" "*/cache2" "*/startupCache" "*/shader-cache"
	"*/crashes" "*/datareporting" "*/minidumps" "*/saved-telemetry-pings"
	"*/global-messages-db.sqlite*" "*/parent.lock" "*/.parentlock" "*.msf"
)
BRAVE_CONFIG_DIR=".config/BraveSoftware"
BRAVE_EXCLUDES=(
	"*/Cache" "*/Code Cache" "*/GPUCache" "*/Service Worker" "*/blob_storage"
	"*ShaderCache" "*Dawn*Cache" "Crash Reports" "BrowserMetrics*" "Singleton*"
	"component_crx_cache" "Safe Browsing" "WidevineCdm" "ZxcvbnData"
	"OptimizationGuide*" "OnDeviceHeadSuggestModel"
)
BACKUP_CONFIG_KDE_LIST=( kglobalshortcutsrc kwinrc plasma-org.kde.plasma.desktop-appletsrc \
			 plasmashellrc yakuakerc )

# Helper functions
log() {
    echo -e "\033[1;32m[BACKUP] $1\033[0m"
}

warn() {
    echo -e "\033[1;33m[WARNING] $1\033[0m"
}

log "initializing backup directories..."
cd "$HOME" || exit
mkdir -p "$BACKUP_DIR/$DOT_FILE"/{.config,gitconfig,vscode} "$BACKUP_DIR/$CONFIG_FILE"

# compress .mozilla, .thunderbird and Brave config
if [ -d "$MOZILLA_DIR" ]; then
	if pgrep -x firefox >/dev/null 2>&1; then
		warn "Firefox appears to be running; close it for a clean backup."
	fi
	log "creating Mozilla archive..."
	tar "${MOZILLA_EXCLUDES[@]/#/--exclude=${MOZILLA_DIR}/firefox/}" \
		-zcf "$BACKUP_DIR/mozilla.tar.gz" "$MOZILLA_DIR"
else
	warn "Directory ${MOZILLA_DIR} does not exist, skipping archive."
fi

if [ -d "$THUNDERBIRD_DIR" ]; then
	if pgrep -x thunderbird >/dev/null 2>&1; then
		warn "Thunderbird appears to be running; close it for a clean backup."
	fi
	log "creating Thunderbird archive..."
	tar "${THUNDERBIRD_EXCLUDES[@]/#/--exclude=${THUNDERBIRD_DIR}/}" \
		-zcf "$BACKUP_DIR/thunderbird.tar.gz" "$THUNDERBIRD_DIR"
else
	warn "Directory ${THUNDERBIRD_DIR} does not exist, skipping archive."
fi

if [ -d "$BRAVE_CONFIG_DIR" ]; then
	if pgrep -x brave >/dev/null 2>&1; then
		warn "Brave Browser appears to be running; close it for a clean backup."
	fi
	log "creating Brave Browser archive..."
	tar "${BRAVE_EXCLUDES[@]/#/--exclude=${BRAVE_CONFIG_DIR}/Brave-Browser/}" \
		-zcf "$BACKUP_DIR/brave.tar.gz" "$BRAVE_CONFIG_DIR"
else
	warn "Directory ${BRAVE_CONFIG_DIR} does not exist, skipping archive."
fi

log "copying dot files and directories..."
for file in "${BACKUP_FILE_LIST[@]}"
do
	[ -f ".${file}" ] && cp -fp ".${file}" "$BACKUP_DIR/$DOT_FILE"
	[ -d ".${file}" ] && cp -frp ".${file}" "$BACKUP_DIR/$DOT_FILE"
done

log "copying application config files..."
for dir in "${BACKUP_CONFIG_DIR_LIST[@]}"
do
	[ -d ".config/${dir}" ] && cp -frp ".config/${dir}" "$BACKUP_DIR/$DOT_FILE/.config/"
done

for file in "${BACKUP_CONFIG_KDE_LIST[@]}"
do
	[ -f ".config/${file}" ] && cp -fp ".config/${file}" "$BACKUP_DIR/$DOT_FILE/.config/"
done

log "copying .gitconfig in all directories..."
[ -e ".gitconfig" ] && cp -fp ".gitconfig" "$BACKUP_DIR/$DOT_FILE/gitconfig/.gitconfig"
[ -e "src/amd/.gitconfig" ] && cp -fp "src/amd/.gitconfig" "$BACKUP_DIR/$DOT_FILE/gitconfig/.gitconfig_amd"
[ -e "src/personal/.gitconfig" ] && cp -fp "src/personal/.gitconfig" "$BACKUP_DIR/$DOT_FILE/gitconfig/.gitconfig_personal"

log "copying VSCode config..."
for file in "$VSCODE_CONFIG/"*.json
do
	if [[ -f "$file" ]]; then
		cp -fp "$file" "$VSCODE_BACKUP/"
	fi
done
[ -d "$VSCODE_CONFIG/snippets" ] && cp -r "$VSCODE_CONFIG/snippets" "$VSCODE_BACKUP/"

log "finalizing backup archives..."
cd "$BACKUP_DIR" || exit
tar -zcf "$DOT_FILE.tar.gz" "$DOT_FILE"
tar -zcf "$CONFIG_FILE.tar.gz" "$CONFIG_FILE"
rm -rf "$DOT_FILE"
rm -rf "$CONFIG_FILE"

log "Backup completed successfully at $BACKUP_DIR"
