# dotfiles

Personal macOS development environment configuration using GNU Stow for dotfile management.

## Overview

This repository contains configurations for a terminal-centric development workflow including:

- **Shell**: Zsh with custom plugins and configurations
- **Editor**: Neovim with extensive plugin setup
- **Terminal**: Ghostty/WezTerm with tmux integration
- **Tools**: Git, fzf, ripgrep, lazygit, k9s, and more
- **Window Management**: AeroSpace + Borders
- **Custom Scripts**: Worktree management, GitHub shortcuts, MOTD

## Quick Start

### Fresh macOS Installation (One-Line)

Run this single command on a fresh Mac to install everything:

```bash
curl -fsSL https://raw.githubusercontent.com/DaKendex/dot/main/bootstrap.sh | bash
```

The bootstrap script will:
- Install Xcode Command Line Tools (if needed)
- Clone this repository to `~/repo/dot` (or custom location)
- Run the main installation script automatically
- Install Homebrew and all packages
- Configure macOS settings
- Symlink dotfiles with GNU Stow

### Alternative: Install Homebrew First (Recommended)

If you encounter issues with Command Line Tools installation, or prefer a more reliable approach:

**Step 1:** Install Homebrew (includes git and other tools):
```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

**Step 2:** Run bootstrap with skip flag:
```bash
curl -fsSL https://raw.githubusercontent.com/DaKendex/dot/main/bootstrap.sh | bash -s -- --skip-xcode-check
```

This method is often more reliable on fresh Macs since Homebrew handles all the necessary dependencies.

### Manual Installation

If you prefer to clone manually:

```bash
# Clone repository
git clone https://github.com/DaKendex/dot.git ~/repo/dot
cd ~/repo/dot

# Run automated setup
./install.sh
```

## Step-by-Step Manual Installation

If you prefer full control over each step:

### 1. Install Homebrew

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> $HOME/.zprofile
eval "$(/opt/homebrew/bin/brew shellenv)"
```

### 2. Clone Repository

```bash
git clone https://github.com/DaKendex/dot.git ~/repo/dot
cd ~/repo/dot
```

### 3. Install Packages

```bash
brew bundle install --file=Brewfile
```

### 4. Symlink Dotfiles

```bash
stow .
```

## Custom Scripts

- `wta`: Git worktree automation with conventional branch naming
- `open-github`: Open current repository in GitHub from tmux
- `motd`: Display message of the day banner
- `dadjoke`: Fetch random dad jokes (Go implementation)
- `agent-bootstrap`: Prompt-free secrets and GitHub access for agent sessions (see below)
- `op-sa-token`: Store/read the agent 1Password service account token (Keychain on macOS)

## Agent Secrets

Remote and unattended AI sessions can't answer 1Password's Touch ID prompts, so `op run`, SSH
pushes through the 1Password agent, and `op-ssh-sign` commit signing all stall. `agent-bootstrap`
sets up each machine so agents work without prompts, while 1Password stays the single source of
truth.

```bash
agent-bootstrap --dry-run   # preview
agent-bootstrap             # one 1Password unlock, then done
agent-bootstrap --rotate    # new service account token (every 90 days)
```

What it sets up (safe to re-run, every step checks state first):

- **`agents` vault + read-only service account** per machine (`agents-<host>-<date>`, 90-day
  expiry). The token lives in the macOS Keychain via `op-sa-token`.
- **GitHub auth key** `~/.ssh/id_ed25519_github`, pinned for `github.com` in `~/.ssh/config` with
  `IdentityAgent none` so git never asks the 1Password agent.
- **GitHub signing key** `~/.ssh/id_ed25519_signing`, set machine-wide in `~/.gitconfig` in place
  of `op-ssh-sign`.
- **`gh` login** from `op://agents/github-agent/token`, only if `gh` isn't already authenticated.

Prerequisite: `gh` needs `admin:public_key` and `admin:ssh_signing_key` to register keys
(`gh auth refresh -h github.com -s admin:public_key,admin:ssh_signing_key`).

### Using secrets

Commit a `.env.op` with references, never values, then run commands through `opa`:

```bash
# .env.op
GITHUB_TOKEN=op://agents/github-agent/token
```

```bash
opa terraform plan
```

`opa` sets the service account token for that one process only, so plain `op` in your shell keeps
using your personal account. Set `OP_ENV_FILE` to use a different file.

### What goes where

The `agents` vault holds only credentials minted for agents. Never copy a secret into it from
another vault; mint a separate, lower-privilege credential instead so it can be revoked on its own.

Ask: *if this leaked from an agent's machine, could it change or destroy something?*

| Vault | Holds | Read by |
|---|---|---|
| `Homelab` / `Private` | Roots, bootstrap secrets, anything that mints credentials | You, with a prompt |
| `CI` | Infra-mutating credentials (Terraform provider tokens, state keys) | CI pipelines only |
| `agents` | Read-only or narrow keys minted for agents | Per-machine service account |

Infrastructure changes go through PRs and CI, not local agent credentials.

### Why not...

- **Forwarding the 1Password SSH agent:** still needs approval on the desktop, which remote
  sessions can't give.
- **Doppler / Infisical:** good tools, but they'd replace 1Password as the source of truth.
- **A service account on existing vaults:** 1Password blocks Personal/Private, and shared vaults
  hold roots that agents shouldn't read.

### Tradeoffs

The SSH keys have no passphrase, so a compromised user account on that machine can push and sign
as you. Scope is limited by per-machine keys you can revoke on GitHub (titled `<host>
authentication` / `<host> signing`), and by the read-only, single-vault, expiring service account.
Rotation is manual: `--rotate`, then revoke the old service account in 1Password (Developer >
Service Accounts).

## macOS Tweaks

The install script configures various macOS settings. You can also apply individual tweaks:

```bash
# Instant dock auto-hide
defaults write com.apple.dock autohide-delay -float 0
defaults write com.apple.dock autohide-time-modifier -int 0
killall Dock

# Disable .DS_Store on network volumes
defaults write com.apple.desktopservices DSDontWriteNetworkStores true

# Enable window dragging with Ctrl+Cmd
defaults write -g NSWindowShouldDragOnGesture -bool true
```

## Repository Structure

```
.config/
├── nvim/          # Neovim configuration
├── tmux/          # Tmux configuration
├── zsh/           # Zsh shell configs and aliases
├── bin/           # Custom executable scripts
├── aerospace/     # Window manager config
├── ghostty/       # Terminal emulator config
└── ...            # Other tool configs

Brewfile           # Homebrew package definitions
bootstrap.sh       # Bootstrap script for fresh installs
install.sh         # Automated setup script
.stowrc            # Stow configuration
```

## Local Configuration Files

Several git-ignored files allow for machine-specific customization:

### `~/.env.zsh`

Sourced early in shell initialization for environment variables and secrets:

```bash
# ~/.env.zsh
export GITHUB_TOKEN="ghp_..."
export AWS_FEDERAL=true          # Enable FIPS endpoints
export CUSTOM_VAR="value"
alias work="cd ~/work-projects"
```

### `~/.sesh.toml`

Additional sesh sessions imported into the main config:

```toml
# ~/.sesh.toml
[[session]]
name = "Work Project"
path = "~/work/my-project"
startup_command = "nvim"
```

## Managing Dotfiles

```bash
# Update Brewfile with current packages
brew bundle dump --force --describe --file=Brewfile

# Re-stow after changes
stow -R .
```

## Troubleshooting

### Command Line Tools Installation Fails

If the automated Command Line Tools installation doesn't work:

1. **Option A:** Install Homebrew first (recommended)
   ```bash
   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
   # Then run bootstrap with: --skip-xcode-check flag
   ```

2. **Option B:** Install Command Line Tools manually
   ```bash
   xcode-select --install
   # Wait for popup, click Install, then re-run bootstrap
   ```

### Stow Conflicts

If stow reports conflicts with existing files:

```bash
cd ~/repo/dot
stow --verbose=2 .  # See detailed conflict list
# Backup conflicting files, then re-run stow
```

### Brew Package Failures

The install script continues even if individual packages fail. To retry failed packages:

```bash
cd ~/repo/dot
brew bundle install --file=Brewfile
```

### Optional personal LiteLLM model

`litellm/personal/gpt-6.2-sol` is an opt-in selector for the companion homelab's
ChatGPT-first Responses route. That companion route may use Copilot only for
confirmed subscription-quota overflow; this selector does not change the default
or direct Copilot selector. It accepts text and images and supports tools.

Provision the gateway's personal workloads before selecting it. Store the
dedicated profile virtual key at
`~/.config/opencode/secrets/litellm-personal-key` with mode `0600`. Do not reuse
the direct Copilot key. The model-specific endpoint is
`https://ai.dakendex.com/personal/v1`. A missing key fails before inference.
Provisioning, quota recovery, and Copilot overflow are handled by the companion
gateway and are not implemented by this selector. Do not activate it until the
gateway acceptance checks pass.

Run the offline standalone fixture from the repository root to verify the
original agent route, personal URL/key override, image retention through a real
read-tool continuation, and missing-key refusal without provider credentials:

```bash
python3 .config/opencode/tests/litellm-personal-opencode.py .config/opencode/opencode.jsonc
```

The fixture uses a temporary home and loopback server. It does not verify live
gateway provisioning or provider acceptance.
