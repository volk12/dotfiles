#!/bin/bash

# Do NOT use 'set -e' or 'set -o pipefail' to allow individual package
# installations (especially in loops) to fail without stopping the entire script.
# We will rely on explicit '||' error handling for specific commands.
# Only critical initial setup commands will use '|| exit 1'
set -u # Ensure all variables are set

if [ "$(uname -s)" != "Linux" ]; then
    exit 0
fi

# Define ANSI color/style codes as variables for readability
# Escape sequence for color/style
ESC="\033["
RESET="${ESC}0m" # Reset all attributes
BOLD="${ESC}1m"  # Bold text

# Standard 8 colors (foreground)
RED="${ESC}31m"
GREEN="${ESC}32m"
YELLOW="${ESC}33m"
BLUE="${ESC}34m"
MAGENTA="${ESC}35m"
CYAN="${ESC}36m"

# Bright colors (often equivalent to bold versions of standard colors)
BRIGHT_RED="${ESC}91m"
BRIGHT_GREEN="${ESC}92m"
BRIGHT_YELLOW="${ESC}93m"
BRIGHT_BLUE="${ESC}94m"
BRIGHT_MAGENTA="${ESC}95m"
BRIGHT_CYAN="${ESC}96m"

# Function to check if package is installed
is_package_installed() {
    # Check if dpkg reports the package is 'install ok installed'
    dpkg -s "$1" 2>/dev/null | grep -q "Status: install ok installed"
}

printf "${BOLD}${CYAN}--- Starting System Setup: Adding Repos, Installing Packages ---${RESET}\n\n"

# ------------------------------------------------------------------------------
# --- 0. Install Core APT Dependencies for Repo Management ---
# ------------------------------------------------------------------------------

# These packages are often needed to add external repositories securely.
# They are installed first to ensure they are available for the repo setup steps.
printf "${BOLD}${CYAN}Installing core dependencies for repository management (curl, gnupg, etc.)...${RESET}\n\n"
if command -v apt-get &> /dev/null; then
    CORE_REPO_DEPS=(
        "curl"
        "wget"
        "gnupg"
        "software-properties-common" # Often needed for add-apt-repository or managing sources
        "apt-transport-https"        # Needed for HTTPS repositories
        "ca-certificates"            # Needed for secure certificate validation
    )
    for dep_pkg in "${CORE_REPO_DEPS[@]}"; do
        printf "${BOLD}${CYAN}Checking and installing core repo dependency: $dep_pkg${RESET}\n\n"
        if ! is_package_installed "$dep_pkg" &> /dev/null; then
            # Package is NOT installed, proceed with installation
            sudo apt-get install -y "$dep_pkg" || printf "${BOLD}${CYAN}Warning: Failed to install core repo dependency: $dep_pkg. Some repo setups may fail.${RESET}\n\n"
        else
            printf "${BOLD}${CYAN}Core repo dependency '$dep_pkg' is already installed. Skipping.${RESET}\n\n"
        fi
    done
else
    printf "${BOLD}${CYAN}Warning: APT package manager not found. Cannot install core repo dependencies.${RESET}\n\n"
fi

# ------------------------------------------------------------------------------
# --- 1. External APT Repositories Setup ---
# ------------------------------------------------------------------------------

printf "${BOLD}${CYAN}Setting up external APT repositories...${RESET}\n\n"

# --- Google Chrome Repository ---
printf "${BOLD}${CYAN}  Setting up Google Chrome repository...${RESET}\n\n"
if [ ! -f /usr/share/keyrings/google-chrome.gpg ]; then
    printf "${BOLD}${CYAN}    Downloading and adding Google Chrome GPG key...${RESET}\n\n"
    curl -fsSL https://dl.google.com/linux/linux_signing_key.pub | \
        sudo gpg --dearmor -o /usr/share/keyrings/google-chrome.gpg || \
        printf "${BOLD}${RED}    Warning: Failed to add Google Chrome GPG key. Chrome installation may fail later.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Google Chrome GPG key already exists.${RESET}\n\n"
fi

# Remove legacy or duplicate Chrome source files in favor of google-chrome.sources
for chrome_legacy_src in /etc/apt/sources.list.d/google-chrome.list /etc/apt/sources.list.d/google-chrome-fixed.sources; do
    if [ -f "$chrome_legacy_src" ] && grep -q "dl\.google\.com/linux/chrome/deb" "$chrome_legacy_src"; then
        printf "${BOLD}${YELLOW}    Removing legacy/duplicate ${chrome_legacy_src##*/} in favor of google-chrome.sources...${RESET}\n\n"
        sudo rm -f "$chrome_legacy_src" || \
            printf "${BOLD}${RED}    Warning: Failed to remove ${chrome_legacy_src##*/}.${RESET}\n\n"
    fi
done

if [ ! -f /etc/apt/sources.list.d/google-chrome.sources ]; then
    printf "${BOLD}${CYAN}    Adding Google Chrome APT repository...${RESET}\n\n"
    sudo tee /etc/apt/sources.list.d/google-chrome.sources > /dev/null <<EOF || printf "${BOLD}${RED}    Warning: Failed to add Google Chrome repository.${RESET}\n\n"
Types: deb
URIs: https://dl.google.com/linux/chrome/deb/
Suites: stable
Components: main
Architectures: amd64
Signed-By: /usr/share/keyrings/google-chrome.gpg
EOF
else
    printf "${BOLD}${GREEN}    Google Chrome APT repository already exists.${RESET}\n\n"
fi

# --- Syncthing Repository ---
printf "${BOLD}${CYAN}  Setting up Syncthing repository...${RESET}\n\n"
if [ ! -f /usr/share/keyrings/syncthing-archive-keyring.gpg ]; then
    printf "${BOLD}${CYAN}    Downloading and adding Syncthing GPG key...${RESET}\n\n"
    curl -fsSL https://syncthing.net/release-key.gpg | \
        sudo gpg --dearmor -o /usr/share/keyrings/syncthing-archive-keyring.gpg || \
        printf "${BOLD}${RED}    Warning: Failed to add Syncthing GPG key. Syncthing installation may fail later.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Syncthing GPG key already exists.${RESET}\n\n"
fi

if [ ! -f /etc/apt/sources.list.d/syncthing.list ]; then
    printf "${BOLD}${CYAN}    Adding Syncthing APT repository...${RESET}\n\n"
    echo "deb [signed-by=/usr/share/keyrings/syncthing-archive-keyring.gpg] https://apt.syncthing.net/ syncthing stable-v2" | \
        sudo tee /etc/apt/sources.list.d/syncthing.list > /dev/null || \
        printf "${BOLD}${RED}    Warning: Failed to add Syncthing repository.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Syncthing APT repository already exists.${RESET}\n\n"
fi

# --- Syncthing APT Pinning Preference ---
printf "${BOLD}${CYAN}  Setting up Syncthing APT pinning preference...${RESET}\n\n"

SYNCTHING_PREF_FILE="/etc/apt/preferences.d/syncthing.pref"

if [ ! -f "$SYNCTHING_PREF_FILE" ]; then
    printf "${BOLD}${CYAN}    Adding Syncthing APT preference file...${RESET}\n\n"
    # Ensure the /etc/apt/preferences.d/ directory exists
    sudo mkdir -p /etc/apt/preferences.d/ || \
        printf "${BOLD}${RED}    Warning: Failed to create /etc/apt/preferences.d/ directory.${RESET}\n\n"

    # Add the preference content to the file
    printf "Package: *\nPin: origin apt.syncthing.net\nPin-Priority: 990\n" | \
        sudo tee "$SYNCTHING_PREF_FILE" > /dev/null || \
        printf "${BOLD}${RED}    Warning: Failed to add Syncthing APT preference file.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Syncthing APT preference file already exists.${RESET}\n\n"
fi

# +++++++++++++++++++++++++++++++++++++++++++++
# START 1Password BLOCK
# --- 1Password Repository ---
printf "${BOLD}${CYAN}  Setting up 1Password repository...${RESET}\n\n"
if [ ! -f /usr/share/keyrings/1password-archive-keyring.gpg ]; then
    printf "${BOLD}${CYAN}    Downloading and adding 1Password GPG key...${RESET}\n\n"
    curl -fsSL https://downloads.1password.com/linux/keys/1password.asc | \
        sudo gpg --dearmor -o /usr/share/keyrings/1password-archive-keyring.gpg || \
        printf "${BOLD}${RED}    Warning: Failed to add 1Password GPG key. 1Password installation may fail later.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    1Password GPG key already exists.${RESET}\n\n"
fi

# Remove legacy 1password.list if present so it doesn't duplicate 1password.sources
if [ -f /etc/apt/sources.list.d/1password.list ] && grep -q "downloads\.1password\.com" /etc/apt/sources.list.d/1password.list; then
    printf "${BOLD}${YELLOW}    Removing legacy 1password.list in favor of 1password.sources...${RESET}\n\n"
    sudo rm -f /etc/apt/sources.list.d/1password.list || \
        printf "${BOLD}${RED}    Warning: Failed to remove legacy 1password.list.${RESET}\n\n"
fi

if [ ! -f /etc/apt/sources.list.d/1password.sources ]; then
    printf "${BOLD}${CYAN}    Adding 1Password APT repository...${RESET}\n\n"
    ONEPASSWORD_ARCH=$(dpkg --print-architecture)
    sudo tee /etc/apt/sources.list.d/1password.sources > /dev/null <<EOF || printf "${BOLD}${RED}    Warning: Failed to add 1Password repository.${RESET}\n\n"
Types: deb
URIs: https://downloads.1password.com/linux/debian/${ONEPASSWORD_ARCH}
Suites: stable
Components: main
Architectures: ${ONEPASSWORD_ARCH}
Signed-By: /usr/share/keyrings/1password-archive-keyring.gpg
EOF
else
    printf "${BOLD}${GREEN}    1Password APT repository already exists.${RESET}\n\n"
fi

# --- Add the debsig-verify policy for enhanced security ---
printf "${BOLD}${CYAN}  Adding 1Password debsig-verify policy...${RESET}\n\n"

# Policy directory and file path
DEBSIG_POLICY_DIR="/etc/debsig/policies/AC2D62742012EA22"
DEBSIG_POLICY_FILE="$DEBSIG_POLICY_DIR/1password.pol"
DEBSIG_KEYRING_DIR="/usr/share/debsig/keyrings/AC2D62742012EA22"
DEBSIG_KEYRING_FILE="$DEBSIG_KEYRING_DIR/debsig.gpg"

# Create policy directory if it doesn't exist
if [ ! -d "$DEBSIG_POLICY_DIR" ]; then
    printf "${BOLD}${CYAN}    Creating debsig policy directory: $DEBSIG_POLICY_DIR${RESET}\n\n"
    sudo mkdir -p "$DEBSIG_POLICY_DIR" || \
        printf "${BOLD}${RED}    Warning: Failed to create debsig policy directory. Debsig verification may not work.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Debsig policy directory already exists: $DEBSIG_POLICY_DIR${RESET}\n\n"
fi

# Download and add the debsig policy file
if [ ! -f "$DEBSIG_POLICY_FILE" ]; then
    printf "${BOLD}${CYAN}    Downloading and adding debsig policy file...${RESET}\n\n"
    curl -fsSL https://downloads.1password.com/linux/debian/debsig/1password.pol | \
        sudo tee "$DEBSIG_POLICY_FILE" > /dev/null || \
        printf "${BOLD}${RED}    Warning: Failed to add debsig policy file. Debsig verification may not work.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Debsig policy file already exists: $DEBSIG_POLICY_FILE${RESET}\n\n"
fi

# Create debsig keyring directory if it doesn't exist
if [ ! -d "$DEBSIG_KEYRING_DIR" ]; then
    printf "${BOLD}${CYAN}    Creating debsig keyring directory: $DEBSIG_KEYRING_DIR${RESET}\n\n"
    sudo mkdir -p "$DEBSIG_KEYRING_DIR" || \
        printf "${BOLD}${RED}    Warning: Failed to create debsig keyring directory. Debsig verification may not work.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Debsig keyring directory already exists: $DEBSIG_KEYRING_DIR${RESET}\n\n"
fi

# Download and add the debsig verification key
if [ ! -f "$DEBSIG_KEYRING_FILE" ]; then
    printf "${BOLD}${CYAN}    Downloading and adding debsig verification key...${RESET}\n\n"
    curl -fsSL https://downloads.1password.com/linux/keys/1password.asc | \
        sudo gpg --dearmor --output "$DEBSIG_KEYRING_FILE" || \
        printf "${BOLD}${RED}    Warning: Failed to add debsig verification key. Debsig verification may not work.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Debsig verification key already exists: $DEBSIG_KEYRING_FILE${RESET}\n\n"
fi
# --- END 1Password BLOCK
# +++++++++++++++++++++++++++++++++++++

# --- Fastfetch Repository ---
printf "${BOLD}${CYAN}  Setting up Fastfetch repository...${RESET}\n\n"

# 1. Add Fastfetch GPG key
FASTFETCH_KEY_ID="7E2E5CB4D4865F21" # Corrected Key ID from Launchpad PPA page
FASTFETCH_KEYRING_FILE="/usr/share/keyrings/fastfetch-archive-keyring.gpg"

if [ ! -f "$FASTFETCH_KEYRING_FILE" ]; then
    printf "${BOLD}${CYAN}    Downloading and adding Fastfetch GPG key...${RESET}\n\n"
    # Fetch the ASCII armored public key from the keyserver to stdout, then pipe to gpg --dearmor
    # We explicitly request ASCII armor output from gpg --export for piping.
    sudo gpg --keyserver hkp://keyserver.ubuntu.com:80 \
             --recv-keys "$FASTFETCH_KEY_ID" && \
    sudo gpg --export --armor "$FASTFETCH_KEY_ID" | \
        sudo gpg --dearmor -o "$FASTFETCH_KEYRING_FILE" || \
        printf "${BOLD}${RED}    Warning: Failed to add Fastfetch GPG key. Fastfetch installation may fail later.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Fastfetch GPG key already exists.${RESET}\n\n"
fi

# 2. Add Fastfetch APT repository to sources
if [ ! -f /etc/apt/sources.list.d/fastfetch.list ]; then
    printf "${BOLD}${CYAN}    Adding Fastfetch APT repository...${RESET}\n\n"
    DISTRO_CODENAME=$(lsb_release -cs) # Get the distribution codename (e.g., jammy, noble)
    echo "deb [signed-by=/usr/share/keyrings/fastfetch-archive-keyring.gpg] https://ppa.launchpadcontent.net/zhangsongcui3371/fastfetch/ubuntu/ ${DISTRO_CODENAME} main" | \
        sudo tee /etc/apt/sources.list.d/fastfetch.list > /dev/null || \
        printf "${BOLD}${RED}    Warning: Failed to add Fastfetch repository.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Fastfetch APT repository already exists.${RESET}\n\n"
fi

# --- Visual Studio Code Repository ---
printf "${BOLD}${CYAN}  Setting up Visual Studio Code repository...${RESET}\n\n"
# Remove conflicting vscode.list if vscode.sources already configures the repo with microsoft.gpg
if [ -f /etc/apt/sources.list.d/vscode.sources ] && [ -f /etc/apt/sources.list.d/vscode.list ] && grep -q "packages.microsoft.gpg" /etc/apt/sources.list.d/vscode.list; then
    printf "${BOLD}${YELLOW}    Removing conflicting vscode.list (vscode.sources already exists)...${RESET}\n\n"
    sudo rm -f /etc/apt/sources.list.d/vscode.list /usr/share/keyrings/packages.microsoft.gpg || \
        printf "${BOLD}${RED}    Warning: Failed to remove conflicting vscode.list.${RESET}\n\n"
fi

if [ ! -f /usr/share/keyrings/microsoft.gpg ]; then
    printf "${BOLD}${CYAN}    Downloading and adding Microsoft GPG key...${RESET}\n\n"
    curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | \
        sudo gpg --dearmor -o /usr/share/keyrings/microsoft.gpg || \
        printf "${BOLD}${RED}    Warning: Failed to add Microsoft GPG key. VS Code installation may fail later.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Microsoft GPG key already exists.${RESET}\n\n"
fi

if ! grep -rq "packages\.microsoft\.com/repos/code" /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources 2>/dev/null; then
    printf "${BOLD}${CYAN}    Adding Visual Studio Code APT repository...${RESET}\n\n"
    echo "deb [arch=amd64,arm64,armhf signed-by=/usr/share/keyrings/microsoft.gpg] https://packages.microsoft.com/repos/code stable main" | \
        sudo tee /etc/apt/sources.list.d/vscode.list > /dev/null || \
        printf "${BOLD}${RED}    Warning: Failed to add Visual Studio Code repository.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Visual Studio Code APT repository already exists.${RESET}\n\n"
fi

# --- Add more repositories here ---
# For example:
# printf "${BOLD}${CYAN}  Setting up Another App repository...${RESET}\n\n"
# ... (GPG key and sources.list.d entry for "Another App") ...

# --- Speedtest CLI Repository ---
# KEEP THIS BLOCK LAST -- the vendor script runs apt update.
printf "${BOLD}${CYAN}  Setting up Speedtest CLI repository...${RESET}\n\n"

# The official script from packagecloud.io should handle adding the GPG key
# and the .list file automatically. We'll check for a common file it creates
# to ensure idempotency.
SPEEDTEST_REPO_FILE="/etc/apt/sources.list.d/ookla_speedtest-cli.list" 

if [ ! -f "$SPEEDTEST_REPO_FILE" ]; then
    printf "${BOLD}${CYAN}    Running official Speedtest CLI repository setup script...${RESET}\n\n"
    # Execute the official script to add the repo and key
    curl -fsSL https://packagecloud.io/install/repositories/ookla/speedtest-cli/script.deb.sh | sudo bash || \
        printf "${BOLD}${RED}    Warning: Failed to run Speedtest CLI repository setup script. Speedtest installation may fail later.${RESET}\n\n"
else
    printf "${BOLD}${GREEN}    Speedtest CLI APT repository already exists.${RESET}\n\n"
fi

# All done with repo setups
printf "${BOLD}${CYAN}External APT repositories setup complete. Updating package lists...${RESET}\n\n"

# ------------------------------------------------------------------------------
# --- 2. Update APT Package Lists and install APT packages ---
# ------------------------------------------------------------------------------

printf "${BOLD}${CYAN}--- Installing Desired APT Packages ---${RESET}\n\n"

if command -v apt &> /dev/null; then # Support Debian / Ubuntu only for now.
    sudo apt-get update || printf "${BOLD}${RED}ERROR: apt update failed. Subsequent package installations may be out of date or fail.${RESET}\n\n"

    # List of APT packages
    APT_PACKAGES=(
        # Core tools
        "tilix"
        "btop"
        "virt-manager"
        "code"
        "fastfetch"
        "speedtest"
        "1password"

        # Browsers
        "google-chrome-stable"

        # File Sync & Backup
        "syncthing"
    )

    for pkg in "${APT_PACKAGES[@]}"; do
        printf "${BOLD}${CYAN}Checking and installing APT package:${RESET} $pkg\n\n"
        if ! is_package_installed "$pkg" &> /dev/null; then
            # Package is NOT installed, proceed with installation
            sudo apt-get install -y "$pkg" || printf "${BOLD}${YELLOW}Warning: Failed to install APT package:${RESET} $pkg ${BOLD}${CYAN}Continuing...${RESET}\n\n"
        else
            printf "${BOLD}${GREEN}Package ${RESET}$pkg${BOLD}${GREEN} is already installed. Skipping.${RESET}\n\n"
        fi
    done
else
    printf "${BOLD}${RED}ERROR: APT package manager not found. Please install APT packages manually.${RESET}\n\n"
fi

# ------------------------------------------------------------------------------
# --- 3. Install Flatpak Packages ---
# ------------------------------------------------------------------------------

printf "${BOLD}${CYAN}--- Installing Desired Flatpak Packages ---${RESET}\n\n"

# Ensure Flatpak is installed before trying to use it.
if ! command -v flatpak &> /dev/null; then
    printf "${BOLD}${YELLOW}Flatpak is not installed. Installing Flatpak...${RESET}\n\n"
    sudo apt-get install -y flatpak || { printf "${BOLD}${RED}Error: Failed to install Flatpak via APT. Cannot install Flatpak apps.${RESET}\n\n"; exit 1; }
    # Add Flathub remote:
    flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo || { printf "${BOLD}${RED}Error: Failed to add Flathub remote.${RESET}\n\n"; exit 1; }
fi

# List of desired Flatpak application IDs
FLATPAK_APPS=(
    "com.calibre_ebook.calibre"
    "com.discordapp.Discord"
    "com.github.tchx84.Flatseal"
    "com.jetbrains.IntelliJ-IDEA-Ultimate"
    "com.mattjakeman.ExtensionManager"
    "com.obsproject.Studio"
    "com.slack.Slack"
    "com.valvesoftware.Steam"
    "io.github.pwr_solaar.solaar"
    "md.obsidian.Obsidian"
    "org.audacityteam.Audacity"
    "org.freedesktop.Piper"
    "org.gimp.GIMP"
    "org.gnome.Aisleriot"
    "org.gnome.DejaDup"
    "org.gnome.Mines"
    "org.gnome.Rhythmbox3"
    "org.gnome.Sudoku"
    "org.gnome.meld"
    "org.inkscape.Inkscape"
    "org.openshot.OpenShot"
    "org.signal.Signal"
    "org.stellarium.Stellarium"
    "org.zotero.Zotero"
)

for app_id in "${FLATPAK_APPS[@]}"; do
    printf "${BOLD}${CYAN}Checking and installing Flatpak:${RESET} $app_id\n\n"
    if ! flatpak info "$app_id" &> /dev/null; then
        flatpak install flathub "$app_id" -y || printf "${BOLD}${YELLOW}Warning: Failed to install Flatpak:${RESET} $app_id ${BOLD}${CYAN}Continuing...${RESET}\n\n"
    else
        printf "${BOLD}${GREEN}Flatpak ${RESET}$app_id${BOLD}${GREEN} is already installed. Skipping.${RESET}\n\n"
    fi
done

printf "${BOLD}${GREEN}--- Package Installation Complete ---${RESET}\n\n"