# PROF OS Ubuntu-style interactive shell. Zsh and Starship remain optional.
case $- in
    *i*) ;;
      *) return;;
esac
HISTCONTROL=ignoreboth
shopt -s histappend
HISTSIZE=1000
HISTFILESIZE=2000
shopt -s checkwinsize

export PATH="$HOME/.local/bin:$PATH"
export EDITOR="${EDITOR:-nano}"
export PROF_MODE="$(cat /tmp/prof-mode.state 2>/dev/null || printf CORE)"

# Ubuntu's familiar user@host:path$ prompt, with a green identity and blue path.
case "$TERM" in
    xterm*|screen*|tmux*|konsole*|*-256color)
        PS1='\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '
        ;;
    *) PS1='\u@\h:\w\$ ';;
esac
case "$TERM" in
    xterm*|rxvt*|konsole*) PS1="\[\e]0;\u@\h: \w\a\]$PS1";;
esac

if [ -x /usr/bin/dircolors ]; then
    eval "$(dircolors -b)"
    alias ls='ls --color=auto'
    alias grep='grep --color=auto'
fi
alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'
alias prof='prof-hub'

if [ -f /usr/share/bash-completion/bash_completion ]; then
    . /usr/share/bash-completion/bash_completion
elif [ -f /etc/bash_completion ]; then
    . /etc/bash_completion
fi
