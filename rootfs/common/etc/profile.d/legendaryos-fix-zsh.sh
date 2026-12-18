# Naprawa kont utworzonych ze starszych obrazow: ~/.p10k.zsh byl tam kopia ~/.zshrc i wczytywal sam siebie
# bez konca (terminal wisial na "Loading terminal..."). Aktualizacja obrazu nie rusza katalogow domowych,
# wiec robimy to przy logowaniu - /etc/profile.d jest czytane przed ~/.zshrc. Stare pliki zostaja jako *.bak.
if [ -n "${ZSH_VERSION:-}" ] && [ -f "$HOME/.p10k.zsh" ] && [ -f /etc/skel/.p10k.zsh ] \
   && grep -q 'oh-my-zsh\.sh' "$HOME/.p10k.zsh" 2>/dev/null; then
    command cp -f "$HOME/.p10k.zsh" "$HOME/.p10k.zsh.bak" && command cp -f /etc/skel/.p10k.zsh "$HOME/.p10k.zsh"
    if grep -q 'Loading terminal' "$HOME/.zshrc" 2>/dev/null; then
        command cp -f "$HOME/.zshrc" "$HOME/.zshrc.bak" && command cp -f /etc/skel/.zshrc "$HOME/.zshrc"
    fi
fi
