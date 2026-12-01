#!/usr/bin/env bash
# Bootstrap a fresh macOS or Ubuntu/Linux machine from the dotfiles repo.
#
# Run AFTER the bare dotfiles repo has been checked out into $HOME
# (see README.md for the checkout steps). Idempotent: safe to re-run.
#
# Usage: bootstrap.sh [--mode=light|full]   (default: full)
#   full   the complete workstation: full Brewfile (+ macOS casks/fonts/App
#          Store apps), Node via fnm + global npm packages, Claude Code and
#          its plugins, macOS system defaults, optional SDKMAN, etc.
#   light  editing/navigation core only: zsh+plugins, tmux+plugins,
#          neovim+plugins, yazi, ripgrep, fzf, zoxide, fd. No Node/SDKMAN/GUI.
set -euo pipefail

ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.config/zsh}"
GH_USER="filipurminsky"
OS="$(uname -s)"   # Darwin | Linux

info() { printf '\033[1;34m==>\033[0m %s\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }

# Non-fatal problem: print loudly, count it, keep going. The final summary
# reports the count and the script exits 1 so CI/unattended callers notice.
WARNCOUNT=0
warn() { printf '\033[1;33m!!\033[0m %s\n' "$1" >&2; WARNCOUNT=$((WARNCOUNT + 1)); }

# Yes/no prompt, default No. Without a tty on stdin (CI, `ssh host bootstrap`),
# auto-answer No: a bare `read` on closed stdin fails and `set -e` would abort
# the whole bootstrap mid-way.
confirm() {
  [ -t 0 ] || { info "$1 — skipped (no tty, defaulting to No)"; return 1; }
  local a
  read -r -p "$1 [y/N] " a
  [ "${a:-N}" = "y" ]
}

# Manifest of what THIS run installs, so teardown.sh reverses only these and
# leaves anything that pre-existed untouched. One fact per line, deduped.
MANIFEST="$HOME/.local/state/dotfiles/bootstrap.manifest"
mkdir -p "$(dirname "$MANIFEST")"

# ~/.claude/settings.json holds an employer-specific `autoMode` block that must
# never reach the public repo. ~/.claude/.gitattributes routes the file through
# this clean filter, which drops the key on every `dotfiles add`. `required`
# makes a commit fail (rather than leak) if jq is missing.
if [ -d "$HOME/.dotfiles" ]; then
  git --git-dir="$HOME/.dotfiles" config filter.strip-automode.clean "jq 'del(.autoMode)'"
  git --git-dir="$HOME/.dotfiles" config filter.strip-automode.required true
fi
record() { grep -qxF "$1" "$MANIFEST" 2>/dev/null || echo "$1" >> "$MANIFEST"; }
# Record paths only when this bootstrap run is about to create them.  Teardown
# uses these entries as its ownership boundary and leaves pre-existing paths
# alone.
record_new_path() { [ -e "$1" ] || record "path:$1"; }
record_new_file() { [ -e "$1" ] || record "file:$1"; }

# Install profile: full (default) or light. See header for what each covers.
MODE=full
while [ $# -gt 0 ]; do
  case "$1" in
    --mode=*) MODE="${1#*=}" ;;
    --mode)   MODE="${2:?--mode needs a value}"; shift ;;
    -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown arg: $1 (try --help)" >&2; exit 2 ;;
  esac
  shift
done
case "$MODE" in light|full) ;; *) echo "invalid --mode: $MODE (light|full)" >&2; exit 2 ;; esac
info "Bootstrap mode: $MODE"

# 1. Homebrew (+ Linux build prerequisites) ---------------------------------
if [ "$OS" = "Linux" ]; then
  info "Installing Linuxbrew prerequisites via apt"
  sudo apt-get update
  for p in build-essential procps curl file git; do
    dpkg -s "$p" >/dev/null 2>&1 || record "apt:$p"   # only packages we add
  done
  sudo apt-get install -y build-essential procps curl file git
fi
if ! have brew; then
  record "brew"
  info "Installing Homebrew"
  NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi
# Put brew on PATH for the rest of this script (prefix differs by OS/arch).
for _b in /opt/homebrew /usr/local /home/linuxbrew/.linuxbrew "$HOME/.linuxbrew"; do
  [ -x "$_b/bin/brew" ] && eval "$("$_b/bin/brew" shellenv)" && break
done

# 2. Brew packages ----------------------------------------------------------
if [ "$MODE" = full ]; then
  if [ -f "$HOME/Brewfile" ]; then
    info "Installing cross-platform packages from ~/Brewfile"
    # One failed formula must not abort the rest of the bootstrap: report it
    # and carry on (re-run bootstrap.sh, or the bundle, once it's fixed).
    brew bundle --file="$HOME/Brewfile" \
      || warn "brew bundle (Brewfile) had failures — re-run: brew bundle --file=~/Brewfile"
  fi
  if [ "$OS" = "Darwin" ] && [ -f "$HOME/Brewfile.macos" ]; then
    info "Installing macOS-only packages from ~/Brewfile.macos"
    # mas entries need an App Store sign-in (mas can't sign in for you), and
    # casks fail on apps already in /Applications that brew didn't install.
    brew bundle --file="$HOME/Brewfile.macos" \
      || warn "brew bundle (Brewfile.macos) had failures — sign in to the App Store, then re-run: brew bundle --file=~/Brewfile.macos"
  fi
else
  # light: editing/navigation core only. git is system-provided (Xcode CLT on
  # macOS, apt prereqs on Linux); zsh on macOS is system-provided but harmless
  # to install fresh, and is needed on Linux.
  info "Installing light package set"
  LIGHT_PKGS=(zsh tmux neovim yazi ripgrep fzf zoxide fd)
  for p in "${LIGHT_PKGS[@]}"; do have "$p" || record "brewpkg:$p"; done
  brew install "${LIGHT_PKGS[@]}"
fi

# 3. Oh My Zsh --------------------------------------------------------------
if [ ! -d "$HOME/.oh-my-zsh" ]; then
  record "omz"
  info "Installing Oh My Zsh"
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
fi

# 4. Custom zsh plugins (live in $ZSH_CUSTOM/plugins, cloned not vendored) ---
info "Installing zsh plugins into $ZSH_CUSTOM/plugins"
mkdir -p "$ZSH_CUSTOM/plugins"
clone_plugin() {  # <repo-url> <dir>
  local dir="$ZSH_CUSTOM/plugins/$2"
  if [ ! -e "$dir" ]; then
    record_new_path "$dir"
    git clone --depth=1 "$1" "$dir"
  fi
}
clone_plugin https://github.com/zsh-users/zsh-autosuggestions      zsh-autosuggestions
clone_plugin https://github.com/zsh-users/zsh-syntax-highlighting  zsh-syntax-highlighting
clone_plugin https://github.com/jeffreytse/zsh-vi-mode             zsh-vi-mode
clone_plugin https://github.com/Aloxaf/fzf-tab                     fzf-tab

# 5. Repo clone helper: prefer anonymous HTTPS (works for public repos with no
#    auth prompt, so unattended runs don't block). Fall back to gh only if the
#    public clone fails (i.e. the repo is private), authenticating then.
clone_repo() {  # <repo> <target>
  [ -e "$2" ] && { info "$2 already present"; return; }
  info "Cloning $1 -> $2"
  record_new_path "$2"
  git clone "https://github.com/$GH_USER/$1.git" "$2" 2>/dev/null && return
  if have gh; then
    info "Public clone failed (private repo?) — authenticating with gh"
    # gh auth login is interactive; only attempt it with a tty.
    if gh auth status >/dev/null 2>&1 || { [ -t 0 ] && gh auth login; }; then
      gh repo clone "$GH_USER/$1" "$2" && return
    fi
  fi
  warn "clone of $1 failed — $2 is missing; later steps that need it will misbehave. Fix: gh repo clone $GH_USER/$1 $2"
}

# 6. Neovim + yazi configs (their own repos) --------------------------------
clone_repo nvim-config "$HOME/.config/nvim"
clone_repo yazi-config "$HOME/.config/yazi"
if have ya; then
  record_new_path "$HOME/.local/share/yazi"
  info "Installing yazi packages"
  ya pkg install || true
fi
# Install Neovim plugins at the commits pinned in lazy-lock.json, so the first
# launch is ready to use. Mason LSPs/formatters and treesitter parsers still
# install in the background on first launch.
if have nvim && [ -f "$HOME/.config/nvim/init.lua" ]; then
  info "Installing Neovim plugins (lazy.nvim restore from lazy-lock.json)"
  nvim --headless "+Lazy! restore" +qa >/dev/null 2>&1 \
    || warn "lazy.nvim restore failed — open nvim and run :Lazy restore"
fi

# 7. tmux: TPM + plugins ----------------------------------------------------
TPM="$HOME/.config/tmux/plugins/tpm"
if [ ! -d "$TPM" ]; then
  record_new_path "$TPM"
  info "Installing TPM"
  git clone --depth=1 https://github.com/tmux-plugins/tpm "$TPM"
fi
info "Installing tmux plugins"
# Run inside a throwaway detached server so tmux.conf (and TPM) is sourced,
# otherwise install_plugins errors with "TMUX_PLUGIN_MANAGER_PATH unset" headless.
tmux new-session -d -s __tpm_install 2>/dev/null || true
"$TPM/bin/install_plugins" >/dev/null 2>&1 || true
tmux kill-session -t __tpm_install 2>/dev/null || true

# 8. Node versions via fnm (full only) --------------------------------------
# Versions live in node-versions next to this script, not hardcoded here —
# edit that file to upgrade, then re-run.
NODE_VERSIONS="$HOME/.config/dotfiles/node-versions"
if [ "$MODE" = full ] && have fnm && [ -f "$NODE_VERSIONS" ]; then
  record_new_path "$HOME/.local/share/fnm"
  info "Installing Node versions via fnm (from node-versions)"
  eval "$(fnm env --shell bash)"
  while read -r ver tag _; do
    case "$ver" in ''|\#*) continue ;; esac
    fnm install "$ver" || warn "fnm install $ver failed"
    if [ "$tag" = default ]; then
      fnm default "$ver" || warn "fnm default $ver failed"
    fi
  done < "$NODE_VERSIONS"
  # Point this shell at the new default so npm below resolves to it.
  fnm use default >/dev/null 2>&1 || true
fi

# 8b. Global npm packages (full only) ---------------------------------------
# Separate bundle file because npm only exists after the fnm step above.
# npm 12 blocks install scripts by default; snyk needs its postinstall to fetch
# the CLI binary, so allow exactly that one, for this run only.
if [ "$MODE" = full ] && have npm && [ -f "$HOME/Brewfile.npm" ]; then
  info "Installing global npm packages from ~/Brewfile.npm"
  npm_config_allow_scripts=snyk brew bundle --file="$HOME/Brewfile.npm" \
    || warn "brew bundle (Brewfile.npm) had failures — re-run: brew bundle --file=~/Brewfile.npm"
fi

# 9. SDKMAN (optional, full only) -------------------------------------------
if [ "$MODE" = full ] && [ ! -d "$HOME/.sdkman" ]; then
  if confirm "Install SDKMAN (Java/Gradle/Maven)?"; then
    record "sdkman"; curl -s "https://get.sdkman.io" | bash
  fi
fi

# 10. Sqlit (full only) ------------------------------------------------------
# Sqlit is distributed on PyPI rather than Homebrew. PyMySQL and psycopg2 are
# the drivers for the MySQL and PostgreSQL connections used by this setup. Pin the known-good release for reproducible
# bootstraps; upgrade it deliberately with `uv tool upgrade sqlit-tui`.
if [ "$MODE" = full ] && have uv; then
  if ! uv tool list | grep -q '^sqlit-tui '; then
    record "uvtool:sqlit-tui"
    info "Installing Sqlit with MySQL + PostgreSQL drivers"
    uv tool install 'sqlit-tui==1.7.0' --with PyMySQL --with psycopg2-binary
  fi
fi

# 10b. Claude Code + its plugins (full only) ---------------------------------
# Native installer (self-updating, lives in ~/.local/bin + ~/.local/share/claude).
# Settings, keybindings and statusline come from this repo; plugins listed under
# enabledPlugins in ~/.claude/settings.json are installed here so they are
# present before the first session. Sign-in happens on first launch.
if [ "$MODE" = full ]; then
  if ! have claude && [ ! -x "$HOME/.local/bin/claude" ]; then
    record "claude"
    info "Installing Claude Code"
    curl -fsSL https://claude.ai/install.sh | bash || warn "Claude Code install failed"
  fi
  CLAUDE_BIN="$(command -v claude || echo "$HOME/.local/bin/claude")"
  if [ -x "$CLAUDE_BIN" ] && have jq && [ -f "$HOME/.claude/settings.json" ]; then
    info "Installing Claude Code plugins from settings.json"
    jq -r '.enabledPlugins // {} | to_entries[] | select(.value) | .key' "$HOME/.claude/settings.json" \
      | while read -r plugin; do
          "$CLAUDE_BIN" plugin list 2>/dev/null | grep -qF "$plugin" && continue
          "$CLAUDE_BIN" plugin install "$plugin" </dev/null \
            || warn "claude plugin install $plugin failed"
        done
  fi
fi

# 11. Default login shell -> zsh (servers default to bash) ------------------
ZSH_BIN="$(command -v zsh || true)"
if [ -n "$ZSH_BIN" ] && [ "${SHELL:-}" != "$ZSH_BIN" ]; then
  if confirm "Set zsh ($ZSH_BIN) as your login shell?"; then
    record "shell:$(getent passwd "$USER" 2>/dev/null | cut -d: -f7 || echo "${SHELL:-}")"
    grep -qx "$ZSH_BIN" /etc/shells || echo "$ZSH_BIN" | sudo tee -a /etc/shells >/dev/null
    chsh -s "$ZSH_BIN"
  fi
fi

# 12. Machine-local git identity -------------------------------------------
if [ ! -f "$HOME/.gitconfig.local" ]; then
  if [ -t 0 ]; then
    record_new_file "$HOME/.gitconfig.local"
    info "Creating ~/.gitconfig.local (git identity — not tracked)"
    read -r -p "  git user.name:  " name
    read -r -p "  git user.email: " email
    printf '[user]\n\tname = %s\n\temail = %s\n' "$name" "$email" > "$HOME/.gitconfig.local"
  else
    warn "no tty — skipped ~/.gitconfig.local; commits have no identity until you create it"
  fi
fi

# 13. macOS desktop: aerospace + sketchybar + borders (full, Darwin only) ---
# AeroSpace registers itself at login. launchd supervises SketchyBar, borders
# and the mic watcher; helpers are compiled before their agents are installed.
if [ "$MODE" = full ] && [ "$OS" = "Darwin" ]; then
  info "Configuring Finicky for Brave profiles"
  python3 "$HOME/.config/dotfiles/setup-finicky.py" || warn "Finicky setup incomplete; see the message above."

  SB="$HOME/.config/sketchybar"

  if [ -f "$SB/bin/btbattery.swift" ]; then
    if have swiftc; then
      record_new_file "$SB/bin/btbattery"
      info "Building btbattery (Bluetooth keyboard battery helper)"
      # -sectcreate embeds Info.plist in the binary. Required, not cosmetic:
      # TCC reads NSBluetoothAlwaysUsageDescription from the __info_plist
      # section and CoreBluetooth aborts without it. See btbattery.swift.
      ( cd "$SB/bin" && swiftc -O btbattery.swift -o btbattery \
          -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist \
          -Xlinker btbattery-Info.plist ) \
        || warn "btbattery build failed — the keyboard battery item stays blank"
    else
      warn "swiftc not found (install Xcode CLT) — skipping btbattery build"
    fi
  fi

  if [ -f "$SB/bin/micstatus.swift" ]; then
    if have swiftc; then
      record_new_file "$SB/bin/micstatus"
      info "Building micstatus (microphone-in-use helper)"
      # Plain build — this one only reads CoreAudio properties, so unlike
      # btbattery it needs no embedded Info.plist and no TCC grant.
      ( cd "$SB/bin" && swiftc -O micstatus.swift -o micstatus ) \
        || warn "micstatus build failed — the microphone item never appears"
    else
      warn "swiftc not found (install Xcode CLT) — skipping micstatus build"
    fi
  fi

  # WiFiSSIDHelper is a real .app bundle, not a bare binary: macOS 14+ only
  # returns the SSID to a process holding Location Services permission, and
  # that grant attaches to a bundle identifier. Only the executable is built;
  # Info.plist is tracked inside the bundle. Ad-hoc signing gives TCC a stable
  # identity to remember the grant against.
  WIFI_APP="$SB/wifi-ssid-helper/WiFiSSIDHelper.app"
  if [ -f "$SB/wifi-ssid-helper/Sources/main.swift" ]; then
    if have swiftc; then
      record_new_file "$WIFI_APP/Contents/MacOS/WiFiSSIDHelper"
      info "Building WiFiSSIDHelper (Wi-Fi network name for the bar)"
      mkdir -p "$WIFI_APP/Contents/MacOS"
      swiftc -O "$SB/wifi-ssid-helper/Sources/main.swift" \
          -o "$WIFI_APP/Contents/MacOS/WiFiSSIDHelper" \
        && codesign --force --sign - "$WIFI_APP" \
        || warn "WiFiSSIDHelper build failed — the wifi item shows no network name"
    else
      warn "swiftc not found (install Xcode CLT) — skipping WiFiSSIDHelper build"
    fi
  fi

  WIFI_AGENT_TEMPLATE="$SB/launchd/com.filipurminsky.sketchybar-wifi-ssid.plist"
  WIFI_AGENT="$HOME/Library/LaunchAgents/com.filipurminsky.sketchybar-wifi-ssid.plist"
  if [ -f "$WIFI_AGENT_TEMPLATE" ] && [ -x "$WIFI_APP/Contents/MacOS/WiFiSSIDHelper" ]; then
    info "Installing the WiFiSSIDHelper launch agent (approve the Location prompt)"
    mkdir -p "$HOME/Library/LaunchAgents"
    sed "s|__HOME__|$HOME|g" "$WIFI_AGENT_TEMPLATE" > "$WIFI_AGENT"
    record "launchagent:com.filipurminsky.sketchybar-wifi-ssid"
    launchctl bootout "gui/$UID/com.filipurminsky.sketchybar-wifi-ssid" 2>/dev/null || true
    launchctl bootstrap "gui/$UID" "$WIFI_AGENT" 2>/dev/null \
      || launchctl load "$WIFI_AGENT" 2>/dev/null || true
  fi

  AGENT_TEMPLATE="$SB/launchd/local.sketchybar.btbattery.plist"
  AGENT="$HOME/Library/LaunchAgents/local.sketchybar.btbattery.plist"
  if [ -f "$AGENT_TEMPLATE" ] && [ -x "$SB/bin/btbattery" ]; then
    info "Installing the btbattery launchd timer"
    mkdir -p "$HOME/Library/LaunchAgents"
    sed "s|__HOME__|$HOME|g" "$AGENT_TEMPLATE" > "$AGENT"
    record "launchagent:local.sketchybar.btbattery"
    # Reload so an edited template takes effect on a re-run. bootout/bootstrap
    # is the modern spelling; fall back to load for older macOS.
    launchctl bootout "gui/$UID/local.sketchybar.btbattery" 2>/dev/null || true
    launchctl bootstrap "gui/$UID" "$AGENT" 2>/dev/null \
      || launchctl load "$AGENT" 2>/dev/null || true
  fi

  if [ -x "$HOME/.config/dotfiles/desktop-services.sh" ]; then
    info "Installing desktop service supervisors"
    "$HOME/.config/dotfiles/desktop-services.sh" \
      || warn "desktop supervisor installation failed"
    for service in sketchybar borders micstatus; do
      record "launchagent:com.filipurminsky.desktop.$service"
    done
  fi

  if [ -x "$HOME/.config/dotfiles/macos-defaults.sh" ]; then
    info "Applying macOS system defaults"
    "$HOME/.config/dotfiles/macos-defaults.sh" || warn "macos-defaults.sh failed"
  fi

  # First launch registers AeroSpace's start-at-login item.
  if [ -d "/Applications/AeroSpace.app" ] && ! pgrep -x AeroSpace >/dev/null 2>&1; then
    info "Launching AeroSpace (registers start-at-login, starts the bar)"
    open -a AeroSpace || true
  fi
fi

# History comes back through atuin sync; 'atuin import auto' would only re-read
# a fresh ~/.zsh_history on top of it. Login needs the encryption key from the
# old machine ('atuin key' there), not just the password.
info "Done. Open a new shell, then restore history: 'atuin login -u filipurminsky' (needs the key from 'atuin key' on the old machine), 'atuin sync'."
if [ "$OS" = "Darwin" ]; then
  info "macOS: grant AeroSpace Accessibility access when prompted (System Settings"
  info "  > Privacy & Security > Accessibility) — it cannot manage windows without it."
fi
# Exit 1 on warnings so unattended callers (CI) notice partial bootstraps.
if [ "$WARNCOUNT" -gt 0 ]; then
  printf '\033[1;33m!!\033[0m bootstrap finished with %d warning(s) — see !! lines above\n' "$WARNCOUNT" >&2
  exit 1
fi
