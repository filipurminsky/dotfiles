#!/usr/bin/env bash
# Reverse what bootstrap.sh set up, leaving the machine as it was before.
#
# Safety model: bootstrap.sh writes a manifest of what IT installed
# (~/.local/state/dotfiles/bootstrap.manifest). Teardown only undoes those
# entries, so anything that pre-existed — including cloned configs and tool
# data — is left untouched.
#
# Usage: teardown.sh [-y|--yes]   (-y = don't prompt)
set -uo pipefail

ASSUME_YES=0
case "${1:-}" in -y|--yes) ASSUME_YES=1 ;; esac

MANIFEST="$HOME/.local/state/dotfiles/bootstrap.manifest"
DOTGIT="$HOME/.dotfiles"

info() { printf '\033[1;34m==>\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m!! \033[0m %s\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }
ask()  { [ "$ASSUME_YES" = 1 ] && return 0; read -r -p "$1 [y/N] " a; [ "${a:-N}" = "y" ]; }
manifest_has() { [ -f "$MANIFEST" ] && grep -qxF "$1" "$MANIFEST"; }

echo "Teardown reverses bootstrap.sh. Pre-existing software is preserved"
echo "(decided by the manifest: $MANIFEST)."
[ -f "$MANIFEST" ] || warn "No manifest found — apt/Homebrew/OMZ/shell will NOT be touched (can't tell what pre-existed)."
ask "Proceed?" || { echo "aborted"; exit 0; }

# 1. Restore login shell FIRST (before anything that could remove zsh) -------
orig_shell="$(grep -E '^shell:' "$MANIFEST" 2>/dev/null | head -1 | cut -d: -f2-)"
if [ -n "$orig_shell" ] && [ "$(getent passwd "$USER" 2>/dev/null | cut -d: -f7)" != "$orig_shell" ]; then
  info "Restoring login shell -> $orig_shell"
  chsh -s "$orig_shell" 2>/dev/null || warn "chsh failed; run manually: chsh -s $orig_shell"
fi

# 2. Paths/files this bootstrap actually created ----------------------------
# Older manifests have no path:/file: entries; that is intentionally treated
# as "ownership unknown", so teardown leaks data rather than deleting it.
if [ -f "$MANIFEST" ]; then
while IFS= read -r entry; do
  case "$entry" in
    path:*)
      target="${entry#path:}"
      case "$target" in
        "$HOME"/.config/zsh/plugins/*|"$HOME"/.config/tmux/plugins/*|\
        "$HOME"/.config/nvim|"$HOME"/.config/yazi|\
        "$HOME"/.local/share/mise|"$HOME"/.local/share/fnm|"$HOME"/.local/share/yazi)
          [ -e "$target" ] && { info "rm $target"; rm -rf -- "$target"; }
          ;;
      esac
      ;;
    file:*)
      target="${entry#file:}"
      case "$target" in
        "$HOME"/.config/sketchybar/bin/btbattery|"$HOME"/.gitconfig.local)
          [ -e "$target" ] && { info "rm $target"; rm -f -- "$target"; }
          ;;
      esac
      ;;
  esac
done < "$MANIFEST"
fi

# 3. btbattery launchd timer (only if bootstrap installed it) ----------------
# The compiled binary and its cache are removed above; this drops the timer.
AGENT="$HOME/Library/LaunchAgents/local.sketchybar.btbattery.plist"
if manifest_has "launchagent:local.sketchybar.btbattery" && [ -f "$AGENT" ]; then
  info "Unloading the btbattery launchd timer"
  launchctl bootout "gui/$UID/local.sketchybar.btbattery" 2>/dev/null \
    || launchctl unload "$AGENT" 2>/dev/null || true
  rm -f "$AGENT"
fi

# WiFiSSIDHelper launch agent, same pattern. Its built executable is a
# manifest file: entry, removed above.
WIFI_AGENT="$HOME/Library/LaunchAgents/com.filipurminsky.sketchybar-wifi-ssid.plist"
if manifest_has "launchagent:com.filipurminsky.sketchybar-wifi-ssid" && [ -f "$WIFI_AGENT" ]; then
  info "Unloading the WiFiSSIDHelper launch agent"
  launchctl bootout "gui/$UID/com.filipurminsky.sketchybar-wifi-ssid" 2>/dev/null \
    || launchctl unload "$WIFI_AGENT" 2>/dev/null || true
  rm -f "$WIFI_AGENT"
fi

if manifest_has "launchagent:local.finicky.login"; then
  info "Removing the Finicky login agent"
  launchctl bootout "gui/$UID/local.finicky.login" 2>/dev/null || true
  rm -f "$HOME/Library/LaunchAgents/local.finicky.login.plist"
fi

for service in sketchybar borders micstatus; do
  label="com.filipurminsky.desktop.$service"
  agent="$HOME/Library/LaunchAgents/$label.plist"
  if manifest_has "launchagent:$label" && [ -f "$agent" ]; then
    info "Unloading $label"
    launchctl bootout "gui/$UID/$label" 2>/dev/null || true
    rm -f "$agent"
  fi
done

# 4. Sqlit (only if bootstrap installed it) ----------------------------------
if manifest_has "uvtool:sqlit-tui" && have uv; then
  info "Removing Sqlit"
  uv tool uninstall sqlit-tui || true
fi

# 4a. gh extensions (only those bootstrap installed) -------------------------
if have gh; then
  grep '^ghext:' "$MANIFEST" 2>/dev/null | cut -d: -f2- | while read -r ext; do
    info "Removing gh extension $ext"
    gh extension remove "${ext#*/}" || true
  done
fi

# 4b. Claude Code (only if bootstrap installed it) ---------------------------
# Removes the native install (launcher + versions). ~/.claude settings are
# tracked dotfiles and go with step 9; session data is left in place.
if manifest_has "claude"; then
  info "Removing Claude Code"
  rm -f "$HOME/.local/bin/claude"
  rm -rf "$HOME/.local/share/claude"
fi

# Node versions, pnpm and every other mise-installed tool live in
# ~/.local/share/mise and go in step 2. So does ~/.local/share/fnm on a machine
# bootstrapped before the move from fnm to mise.

# 5. SDKMAN (legacy: only machines bootstrapped before mise replaced it) -----
if manifest_has "sdkman" && [ -d "$HOME/.sdkman" ]; then
  info "rm ~/.sdkman"; rm -rf "$HOME/.sdkman"
fi

# 6. Oh My Zsh (only if bootstrap installed it) ------------------------------
if manifest_has "omz" && [ -d "$HOME/.oh-my-zsh" ]; then
  info "rm ~/.oh-my-zsh"; rm -rf "$HOME/.oh-my-zsh"
fi

# 7. Homebrew (only if bootstrap installed it — else leave it + its formulae) -
if manifest_has "brew"; then
  for p in /home/linuxbrew/.linuxbrew /opt/homebrew /usr/local/Homebrew; do
    [ -x "$p/bin/brew" ] || continue
    info "Removing Homebrew + all its formulae at $p"
    sudo rm -rf "$p"
  done
  rm -rf "$HOME/.cache/Homebrew" "$HOME/.bundle"
elif have brew; then
  warn "Homebrew pre-existed — leaving it. To drop only this setup's formulae,"
  warn "review and run:  brew bundle --file ~/Brewfile cleanup"
fi

# 8. apt packages bootstrap added (and nothing else) -------------------------
apt_pkgs="$(grep -E '^apt:' "$MANIFEST" 2>/dev/null | cut -d: -f2- | tr '\n' ' ')"
if [ -n "${apt_pkgs// /}" ]; then
  info "apt packages bootstrap installed:$apt_pkgs"
  if ask "Purge them?"; then
    # shellcheck disable=SC2086
    sudo apt-get purge -y $apt_pkgs && sudo apt-get autoremove -y
  fi
fi

# 9. Optional: remove the dotfiles checkout itself ---------------------------
if [ -d "$DOTGIT" ] && ask "Also remove the dotfiles files + bare repo (~/.dotfiles)?"; then
  if git --git-dir="$DOTGIT" --work-tree="$HOME" rev-parse >/dev/null 2>&1; then
    git --git-dir="$DOTGIT" --work-tree="$HOME" ls-files -z \
      | while IFS= read -r -d '' f; do rm -f "$HOME/$f"; done
  fi
  rm -rf "$DOTGIT"
  if [ -d "$HOME/.dotfiles-backup" ]; then
    info "Restoring files the checkout had backed up (~/.dotfiles-backup)"
    cp -a "$HOME/.dotfiles-backup/." "$HOME/" 2>/dev/null || true
    rm -rf "$HOME/.dotfiles-backup"
  fi
fi

# 10. Remove the manifest itself ----------------------------------------------
rm -f "$MANIFEST"; rmdir "$(dirname "$MANIFEST")" 2>/dev/null || true

info "Teardown complete. Start a fresh login shell."
