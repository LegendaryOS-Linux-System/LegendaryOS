# LegendaryOS - ~/.zshrc (zsh + Oh My Zsh + powerlevel10k, jak w HackerOS)

# motd (LegendaryOS motd): wypisuje tekst, wiec musi byc PRZED instant promptem p10k (inaczej p10k ostrzega o wyjsciu
# konsoli). Raz na powloke interaktywna: MOTD_SHOWN jest ustawiane tez przez /etc/profile.d/motd.sh (powloki logowania).
# `motd disable` / ~/.hushlogin wylacza; `motd set-lang pl` zmienia jezyk.
if [[ -o interactive && -z "$MOTD_SHOWN" && -x /usr/bin/motd ]]; then
  /usr/bin/motd --login
  export MOTD_SHOWN=1
fi

# Instant prompt powerlevel10k - musi byc na samej gorze. Wszystko, co cos wypisuje albo pyta, musialoby byc WYZEJ.
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="powerlevel10k/powerlevel10k"

# system atomowy: Oh My Zsh przychodzi z obrazem, nie aktualizuje sie sam
zstyle ':omz:update' mode disabled

# zsh-syntax-highlighting musi byc ostatnia wtyczka; compinit wywoluje Oh My Zsh
plugins=(git zsh-autosuggestions zsh-syntax-highlighting)
source $ZSH/oh-my-zsh.sh

zstyle ':completion:*' menu select

export LS_COLORS="di=1;34:ln=1;36:so=1;35:pi=1;33:ex=1;32"
alias ls='ls --color=auto'
alias ll='ls -lah --color=auto'

# klikalny link:  link "tekst" "https://..."
function link() {
    echo -e "\e[1;31m\e]8;;$2\a$1\e]8;;\a\e[0m"
}

function openlink() {
    if command -v xdg-open >/dev/null; then
        xdg-open "$1" >/dev/null 2>&1 &
    else
        echo "Nie mozna otworzyc linku: $1"
    fi
}

HISTFILE=~/.zsh_history
HISTSIZE=5000
SAVEHIST=5000
setopt HIST_IGNORE_DUPS
setopt MENU_COMPLETE

export PATH="$HOME/.local/bin:$PATH"

# prompt: zmieniasz przez `p10k configure` albo edytujac ~/.p10k.zsh
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh
