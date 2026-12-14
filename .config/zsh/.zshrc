# ==============================
# Essential System Setup
# ==============================
export LC_ALL="en_US.UTF-8"
export LANG="en_US.UTF-8"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_DATA_HOME="$HOME/.local/share"

autoload -U +X bashcompinit && bashcompinit

# ==============================
# Plugin & Configuration Loading
# ==============================

# Zap plugin manager
[ -f "${XDG_DATA_HOME:-$HOME/.local/share}/zap/zap.zsh" ] && source "${XDG_DATA_HOME:-$HOME/.local/share}/zap/zap.zsh"

# Plugin list
export ZAP_GIT_PREFIX="git@github.com:"
plug "zap-zsh/supercharge"
plug "zsh-users/zsh-autosuggestions"
plug "hlissner/zsh-autopair"
plug "MichaelAquilina/zsh-you-should-use"
# The plugin checks for eza before the user PATH is set.
PATH="/opt/homebrew/bin:$PATH" plug "zap-zsh/exa"
plug "zsh-users/zsh-syntax-highlighting"
# plug "jeffreytse/zsh-vi-mode"
export VI_MODE_ESC_INSERT="kj" && plug "zap-zsh/vim"
plug "zsh-users/zsh-history-substring-search"

# Custom Configs - Auto-source all .zsh files in the config directory
# First source the environment file if it exists
[ -f "$HOME/.env.zsh" ] && plug "$HOME/.env.zsh"

# Then source all .zsh files in the config directory
for file in "$XDG_CONFIG_HOME/zsh"/*.zsh; do
  [ -f "$file" ] && plug "$file"
done

# Special case for 1Password plugins if they exist
[ -f "$XDG_CONFIG_HOME/op/plugins.sh" ] && plug "$XDG_CONFIG_HOME/op/plugins.sh"

# ==============================
# Environment Variables
# ==============================

# User PATH Configuration
export PATH="/usr/local/bin:$PATH"
export PATH="$HOME/.local/bin:$PATH"
export PATH="/opt/homebrew/bin:$PATH"
export PATH="$HOME/.config/bin:$PATH"

# Bob (Neovim version manager)
export PATH="$HOME/.local/share/bob/nvim-bin:$PATH"

# Go Path
export GOPATH=$HOME/go
export GOROOT="$(brew --prefix golang)/libexec"
export PATH="$PATH:${GOPATH}/bin:${GOROOT}/bin"

# Brew Zsh completion
if type brew &>/dev/null; then
  FPATH="$(brew --prefix)/share/zsh/site-functions:${FPATH}"
fi

# Initialize completion system once after FPATH is fully built
autoload -Uz compinit && compinit -C

# fzf integration
source <(fzf --zsh)

# assume completion
if type assume &>/dev/null; then
  fpath=($HOME/.granted/zsh_autocomplete/assume/ $fpath)
  fpath=($HOME/.granted/zsh_autocomplete/granted/ $fpath)
  alias assume=". assume"
fi

# kubctl completion
if type kubectl &>/dev/null; then
  source <(kubectl completion zsh)
fi
# Kubecolor completion
if type kubecolor &>/dev/null; then
  source <(kubecolor completion zsh)
  compdef kubecolor=kubectl
fi

# terraform completion
if type terraform &>/dev/null; then
  terraform_path=$(which terraform)
  complete -o nospace -C "$terraform_path" terraform
  complete -o nospace -C "$terraform_path" tf
fi

# Zoxide initialization
eval "$(zoxide init zsh)"

# Preferred editor for local and remote sessions
if [[ -n $SSH_CONNECTION ]]; then
  export EDITOR='vi'
else
  export EDITOR='nvim'
fi

# Ripgrep (rg) integration with fzf
if type rg &>/dev/null; then
  export FZF_DEFAULT_COMMAND='rg --files'
  export FZF_DEFAULT_OPTS='-m --height 50% --border'
fi

# 1Password SSH Agent
export SSH_AUTH_SOCK=$HOME/.1password/agent.sock

# ==============================
# Shell History Configuration
# ==============================

export HISTSIZE=110000
export SAVEHIST=100000
export HISTFILE=~/.histfile

setopt append_history       # Append history
setopt hist_ignore_all_dups # No duplicate history entries
unsetopt hist_ignore_space  # Ignore space-prefixed commands
setopt hist_reduce_blanks   # Trim blanks
setopt hist_verify          # Show before executing history commands
setopt inc_append_history   # Add commands as they are typed
setopt share_history        # Share history between sessions
setopt bang_hist            # Enable `!keyword` expansion

# ==============================
# Shell Behavior & Keybindings
# ==============================

# Load Starship if necessary
type starship_zle-keymap-select >/dev/null ||
  {
    eval "$($(brew --prefix)/bin/starship init zsh)"
  }

# History substring search keybindings
bindkey -M vicmd 'k' history-substring-search-up
bindkey -M vicmd 'j' history-substring-search-down
bindkey '^[[A' history-substring-search-up
bindkey '^[OA' history-substring-search-up
bindkey '^[[B' history-substring-search-down
bindkey '^[OB' history-substring-search-down
bindkey -M vicmd '^[[A' history-substring-search-up
bindkey -M vicmd '^[OA' history-substring-search-up
bindkey -M vicmd '^[[B' history-substring-search-down
bindkey -M vicmd '^[OB' history-substring-search-down
bindkey -M viins '^[[A' history-substring-search-up
bindkey -M viins '^[OA' history-substring-search-up
bindkey -M viins '^[[B' history-substring-search-down
bindkey -M viins '^[OB' history-substring-search-down
bindkey -r '^X'

# Edit command line bindings
export VISUAL=nvim
export EDITOR="$VISUAL"
autoload -U edit-command-line
zle -N edit-command-line
bindkey '^xe' edit-command-line
bindkey -M vicmd 'v' edit-command-line

# ==============================
# Functions & Scripts
# ==============================

# Banner MOTD
if type motd &>/dev/null; then
  motd
fi

# ==============================
# Command-Line Tools & Utilities
# ==============================

# YubiKey - Disable OTP (Commented Out)
# if ! [[ $(which ykman) ]]; then
#   brew install ykman
# fi
# for serial in $(ykman list -s); do
#   echo "Disabling OTP for Serial $serial"
#   ykman --device $serial config usb --disable OTP --force
#   echo "--- $serial ---"
#   ykman --device $serial info
#   echo
# done

export GPG_TTY=$(tty)

# opencode
export PATH=/Users/kenji.freitas/.opencode/bin:$PATH

. "$HOME/.local/share/../bin/env"
