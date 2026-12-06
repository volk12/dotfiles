#!/bin/bash

# run_after_install-tools.sh - Post-chezmoi installation script for new machines
set -euo pipefail # Exit on error, prevent unset variables, pipe errors

OS_NAME="$(uname -s)"
if [ "$OS_NAME" != "Linux" ] && [ "$OS_NAME" != "Darwin" ]; then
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

printf "${BOLD}${CYAN}--- Starting Terminal Config Setup (OMZ / Plugins / Starship / Fonts / Tools) ---${RESET}\n\n"

# --- macOS Homebrew & Package Setup ---
if [ "$OS_NAME" = "Darwin" ]; then
    printf "${BOLD}${CYAN}Checking Homebrew installation...${RESET}\n\n"
    if ! command -v brew &> /dev/null; then
        if [ -x /opt/homebrew/bin/brew ]; then
            eval "$(/opt/homebrew/bin/brew shellenv)"
        elif [ -x /usr/local/bin/brew ]; then
            eval "$(/usr/local/bin/brew shellenv)"
        else
            printf "${BOLD}${CYAN}Installing Homebrew...${RESET}\n\n"
            /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
            if [ -x /opt/homebrew/bin/brew ]; then
                eval "$(/opt/homebrew/bin/brew shellenv)"
            elif [ -x /usr/local/bin/brew ]; then
                eval "$(/usr/local/bin/brew shellenv)"
            fi
        fi
    else
        printf "${BOLD}${GREEN}Homebrew is already installed. Skipping.${RESET}\n\n"
    fi

    BREW_FORMULAE=(
        "starship"
        "fastfetch"
        "btop"
        "fzf"
    )
    for pkg in "${BREW_FORMULAE[@]}"; do
        printf "${BOLD}${CYAN}Checking and installing Homebrew formula: $pkg${RESET}\n\n"
        if ! brew list --formula "$pkg" &> /dev/null && ! command -v "$pkg" &> /dev/null; then
            brew install "$pkg" || printf "${BOLD}${YELLOW}Warning: Failed to install $pkg. Continuing...${RESET}\n\n"
        else
            printf "${BOLD}${GREEN}$pkg is already installed. Skipping.${RESET}\n\n"
        fi
    done

    printf "${BOLD}${CYAN}Checking and installing FiraCode Nerd Font cask...${RESET}\n\n"
    if ! brew list --cask font-fira-code-nerd-font &> /dev/null; then
        brew install --cask font-fira-code-nerd-font || printf "${BOLD}${YELLOW}Warning: Failed to install font-fira-code-nerd-font. Continuing...${RESET}\n\n"
    else
        printf "${BOLD}${GREEN}font-fira-code-nerd-font is already installed. Skipping.${RESET}\n\n"
    fi
fi

# --- Oh My Zsh Installation ---
printf "${BOLD}${CYAN}Installing Oh My Zsh...${RESET}\n\n"
if [ ! -d "$HOME/.oh-my-zsh" ]; then
    # --keep-zshrc: Crucial flag to prevent installer from modifying existing .zshrc
    # --unattended: Runs without user interaction (e.g., prompts for .zshrc overwrite)
    # --skip-chsh: Prevents the installer from trying to change the default shell
    if ! sh -c "$(curl -fsSL https://raw.github.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended --keep-zshrc --skip-chsh; then
        printf "${BOLD}${RED}Error: Failed to install Oh My Zsh. Aborting plugin setup.${RESET}\n\n"
        exit 1
    fi
else
    printf "${BOLD}${GREEN}Oh My Zsh is already installed. Skipping.${RESET}\n\n"
fi

# --- Zsh Plugin Installation (Autosuggestions & Syntax Highlighting) ---
# Ensure ZSH_CUSTOM is defined; OMZ usually sets it to $HOME/.oh-my-zsh/custom
ZSH_CUSTOM=${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom} 

printf "${BOLD}${CYAN}Installing zsh-autosuggestions plugin...${RESET}\n\n"
if [ ! -d "${ZSH_CUSTOM}/plugins/zsh-autosuggestions" ]; then
    git clone https://github.com/zsh-users/zsh-autosuggestions "${ZSH_CUSTOM}/plugins/zsh-autosuggestions"
else
    printf "${BOLD}${GREEN}zsh-autosuggestions already installed. Skipping.${RESET}\n\n"
fi

printf "${BOLD}${CYAN}Installing zsh-syntax-highlighting plugin...${RESET}\n\n"
if [ ! -d "${ZSH_CUSTOM}/plugins/zsh-syntax-highlighting" ]; then
    git clone https://github.com/zsh-users/zsh-syntax-highlighting.git "${ZSH_CUSTOM}/plugins/zsh-syntax-highlighting"
else
    printf "${BOLD}${GREEN}zsh-syntax-highlighting already installed. Skipping.${RESET}\n\n"
fi

if [ "$OS_NAME" = "Linux" ]; then
    # --- Starship Installation ---
    printf "${BOLD}${CYAN}Installing Starship...${RESET}\n\n"
    # Check if starship is already in PATH
    if ! command -v starship &> /dev/null; then
        curl -fsSL https://starship.rs/install.sh | sh -s -- -y # -y for non-interactive
    else
        printf "${BOLD}${GREEN}Starship is already installed. Skipping.${RESET}\n\n"
    fi

    # --- FiraCode Nerd Font Installation ---
    printf "${BOLD}${CYAN}Installing FiraCode Nerd Font...${RESET}\n\n"
    FONT_INSTALL_DIR="$HOME/.local/share/fonts/FiraCode"
    # Check if the font installation directory exists and contains font files
    # This is a more robust check than relying solely on fc-list's immediate cache state
    if [ ! -d "$FONT_INSTALL_DIR" ] || [ -z "$(find "$FONT_INSTALL_DIR" -maxdepth 1 -type f \( -name "*.ttf" -o -name "*.otf" \) -print -quit)" ]; then
        # Dynamically get the latest release version from GitHub API
        LATEST_RELEASE_TAG=$(curl -fsSL "https://api.github.com/repos/ryanoasis/nerd-fonts/releases/latest" | grep -Po '"tag_name": "\K[^"]*' || true)
        
        if [ -z "$LATEST_RELEASE_TAG" ]; then
            printf "${BOLD}${RED}Error: Could not determine the latest Nerd Fonts release tag. Skipping font installation.${RESET}\n\n"
        else
            printf "${BOLD}${CYAN}Latest Nerd Fonts release detected:${RESET} $LATEST_RELEASE_TAG\n\n"
            FONT_DIR="$HOME/.local/share/fonts/FiraCode" # User-specific font directory
            mkdir -p "$FONT_DIR"

            FONT_ZIP_URL="https://github.com/ryanoasis/nerd-fonts/releases/download/${LATEST_RELEASE_TAG}/FiraCode.zip"
            TEMP_ZIP_PATH="/tmp/FiraCodeNerdFont_${LATEST_RELEASE_TAG}.zip"

            printf "${BOLD}${CYAN}Downloading FiraCode Nerd Font from:${RESET} $FONT_ZIP_URL\n\n"
            curl -fsSL "$FONT_ZIP_URL" -o "$TEMP_ZIP_PATH"

            printf "${BOLD}${CYAN}Unzipping FiraCode Nerd Font to${RESET} $FONT_DIR\n\n"
            unzip -o "$TEMP_ZIP_PATH" -d "$FONT_DIR"

            printf "${BOLD}${CYAN}Cleaning up temporary files...${RESET}\n\n"
            rm "$TEMP_ZIP_PATH"

            printf "${BOLD}${CYAN}Refreshing font cache...${RESET}\n\n"
            fc-cache -fv

            printf "${BOLD}${GREEN}FiraCode Nerd Font installed.${RESET}\n\n"
        fi
    else
        printf "${BOLD}${GREEN}FiraCode Nerd Font already detected. Skipping.${RESET}\n\n"
    fi

    # --- Add vte.sh symlink ---
    printf "${BOLD}${CYAN}Creating /etc/profile.d/vte.sh symlink...${RESET}\n\n"

    TARGET_FILE="/etc/profile.d/vte-2.91.sh"
    SYMLINK_PATH="/etc/profile.d/vte.sh"

    if [ -L "$SYMLINK_PATH" ]; then
        printf "${BOLD}${GREEN}Symlink '$SYMLINK_PATH' already exists and points to a file/directory. Skipping.${RESET}\n\n"
    elif [ -e "$SYMLINK_PATH" ]; then
        printf "${BOLD}${RED}Error: '$SYMLINK_PATH' exists but is not a symlink. Skipping to prevent overwrite.${RESET}\n\n"
    else
        # Check if the target file exists before creating the symlink
        if [ -e "$TARGET_FILE" ]; then
            if sudo ln -s "$TARGET_FILE" "$SYMLINK_PATH"; then
                printf "${BOLD}${GREEN}Symlink '$SYMLINK_PATH' created.${RESET}\n\n"
            else
                printf "${BOLD}${RED}ERROR: Failed to create symlink $SYMLINK_PATH${RESET}\n\n"
            fi
        else
            printf "${BOLD}${RED}ERROR: Target file '$TARGET_FILE' does not exist. Cannot create symlink '$SYMLINK_PATH'.${RESET}\n\n"
        fi
    fi
fi

printf "${BOLD}${GREEN}--- Post-chezmoi installation script finished ---${RESET}\n\n"