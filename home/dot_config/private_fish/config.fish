# Load aliases
for file in (find ~/.config/fish/aliases -type f); source $file; end

# Load theme config
source ~/.config/fish/theme.fish

# Load env variables
source ~/.config/fish/env.fish

# Fish options
set -g fish_prompt_pwd_dir_length 1
set -g full_length_dirs 1

if status is-interactive; and test (uname) = Darwin
    SSH_AUTH_SOCK=(launchctl getenv SSH_AUTH_SOCK) /usr/bin/ssh-add -q --apple-load-keychain 2>/dev/null
end

# Hook direnv
direnv hook fish | source

# fzf
fzf --fish | source

# zoxide
zoxide init --cmd cd fish | source

# Added by OrbStack: command-line tools and integration
source ~/.orbstack/shell/init2.fish 2>/dev/null || :

# Mise
mise activate fish | source

# pop completions
pop completion fish | source
