#!/bin/bash

set -euo pipefail

if [ "$(uname -s)" != "Darwin" ]; then
  echo "This installer only supports macOS."
  exit 1
fi

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
FONT_DIR="$HOME/Library/Fonts"
APP_FONT="$FONT_DIR/sketchybar-app-font.ttf"

if ! xcode-select -p >/dev/null 2>&1; then
  echo "Installing Apple Command Line Tools. Rerun this script when the installation finishes."
  xcode-select --install
  exit 0
fi

if ! command -v brew >/dev/null 2>&1; then
  echo "Installing Homebrew."
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

if [ -x /opt/homebrew/bin/brew ]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
elif [ -x /usr/local/bin/brew ]; then
  eval "$(/usr/local/bin/brew shellenv)"
fi

install_formula() {
  local formula="$1"
  if brew list --formula "$formula" >/dev/null 2>&1; then
    echo "$formula is already installed."
  else
    brew install "$formula"
  fi
}

install_cask() {
  local cask="$1"
  local token="${cask##*/}"
  if brew list --cask "$token" >/dev/null 2>&1; then
    echo "$token is already installed."
  else
    brew install --cask "$cask"
  fi
}

# Patched SketchyBar build for the macOS 27.2 click bug (FelixKratz/SketchyBar#852).
# Switch back to FelixKratz/formulae once the fix ships upstream.
brew tap strayer/tap
install_formula strayer/tap/sketchybar
install_formula fastfetch
install_formula starship
install_formula nowplaying-cli
install_formula macmon
install_formula neovim
install_formula neovide
install_formula ripgrep
install_formula fd

if ! command -v jq >/dev/null 2>&1; then
  install_formula jq
fi

install_cask nikitabobko/tap/aerospace
install_cask ghostty
install_cask font-sf-pro
install_cask font-jetbrains-mono-nerd-font
install_cask sf-symbols

if [ ! -e "$HOME/Applications/Neovide.app" ] && [ ! -L "$HOME/Applications/Neovide.app" ]; then
  mkdir -p "$HOME/Applications"
  ln -s "$(brew --prefix neovide)/Neovide.app" "$HOME/Applications/Neovide.app"
fi

mkdir -p "$FONT_DIR"
# Vendored build: upstream sketchybar-app-font plus custom Phi, Freebuff and Zeron glyphs (see sketchybar/fonts/).
cp "$REPO_DIR/sketchybar/fonts/sketchybar-app-font.ttf" "$APP_FONT"

"$REPO_DIR/link.sh"

# Relink automatically whenever git changes the checkout (pull, checkout, rebase).
git -C "$REPO_DIR" config core.hooksPath .githooks

# Reserve three-finger horizontal swipes for AeroSpace; leave four-finger gestures intact.
defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerHorizSwipeGesture -int 0
defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerHorizSwipeGesture -int 0

SWIPE_DIR="$HOME/.local/share/aerospace-swipe"
if [ ! -d "$SWIPE_DIR/.git" ]; then
  git clone https://github.com/acsandmann/aerospace-swipe.git "$SWIPE_DIR"
fi
if launchctl print "gui/$(id -u)/com.acsandmann.swipe" >/dev/null 2>&1; then
  echo "aerospace-swipe is already running."
else
  make -C "$SWIPE_DIR" install
fi

SUDOERS_SOURCE="$REPO_DIR/sketchybar/helper/sketchybar-power-mode.sudoers"
SUDOERS_TEMP="$(mktemp)"
trap 'rm -f "$SUDOERS_TEMP"' EXIT
sed "s/^veer /$USER /" "$SUDOERS_SOURCE" > "$SUDOERS_TEMP"
/usr/sbin/visudo -cf "$SUDOERS_TEMP" >/dev/null

POWER_HELPER_SOURCE="$REPO_DIR/sketchybar/helper/sketchybar-power-mode"
POWER_HELPER_TARGET="/usr/local/libexec/sketchybar-power-mode"
SUDOERS_TARGET="/etc/sudoers.d/sketchybar-power-mode"

if [ -x "$POWER_HELPER_TARGET" ] && cmp -s "$POWER_HELPER_SOURCE" "$POWER_HELPER_TARGET" && [ -f "$SUDOERS_TARGET" ]; then
  echo "Battery power-mode helper is already installed."
else
  sudo mkdir -p /usr/local/libexec /etc/sudoers.d
  sudo install -o root -g wheel -m 755 "$POWER_HELPER_SOURCE" "$POWER_HELPER_TARGET"
  sudo install -o root -g wheel -m 440 "$SUDOERS_TEMP" "$SUDOERS_TARGET"
  sudo /usr/sbin/visudo -cf "$SUDOERS_TARGET"
fi

if brew services list | awk '$1 == "sketchybar" && $2 == "started" { found = 1 } END { exit !found }'; then
  sketchybar --reload
  echo "SketchyBar reloaded."
else
  brew services start sketchybar
fi

if pgrep -x AeroSpace >/dev/null 2>&1; then
  echo "AeroSpace is already running."
else
  open -a AeroSpace
fi

echo
echo "Setup complete."
echo "Grant Accessibility access to AeroSpace and SketchyBar in System Settings."
echo "Hide the stock menu bar and keep Displays have separate Spaces enabled."
