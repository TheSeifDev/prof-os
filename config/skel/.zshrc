# PROF OS v2 shell defaults
export PATH="$HOME/.local/bin:$PATH"
export EDITOR="${EDITOR:-nvim}"
export PROF_MODE="$(cat /tmp/prof-mode.state 2>/dev/null || printf CORE)"

if command -v eza >/dev/null 2>&1; then
  alias ls='eza --icons'
  alias ll='eza -la --icons'
fi
if command -v batcat >/dev/null 2>&1; then
  alias cat='batcat --paging=never'
fi
alias prof='prof-hub'

if command -v starship >/dev/null 2>&1; then
  eval "$(starship init zsh)"
fi
