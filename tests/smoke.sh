#!/usr/bin/env bash
set -euo pipefail

[[ $(id -u) == 0 && $PWD == /workspace && $SHELL == /bin/zsh ]]
workspace doctor
python -B -c 'import ssl, sqlite3'
skills=(/opt/workspace/skills/*/SKILL.md)
[[ ${#skills[@]} == 16 && -s "$HOME/.agents/skills/using-superpowers/SKILL.md" ]]
[[ -x "$HOME/.agents/skills/brainstorming/scripts/start-server.sh" ]]
python -B "$CLAUDE_CONFIG_DIR/skills/ui-ux-pro-max/scripts/search.py" dashboard --domain style -n 1 --json |
    jq -e '.count == 1' >/dev/null

# Ask Git for a fake credential offline. Never print credentials to CI logs.
export GH_TOKEN=github_pat_offline_test GIT_TERMINAL_PROMPT=0
credential=$(printf 'protocol=https\nhost=github.com\n\n' | git credential fill)
[[ $credential == *"password=$GH_TOKEN"* ]]
if printf 'protocol=https\nhost=example.org\n\n' | git credential fill 2>/dev/null | grep -q "$GH_TOKEN"; then
    echo "GitHub credential returned for another host" >&2
    exit 1
fi

[[ -r /usr/share/doc/fzf/examples/completion.zsh && -r /usr/share/doc/fzf/examples/key-bindings.zsh ]]
zsh -ic '
    (( $+aliases[ports] && $+aliases[ws] )) &&
    [[ $HISTFILE == /root/.history/zsh_history ]] &&
    (( $+functions[_zsh_autosuggest_start] && $+functions[_zsh_highlight] )) &&
    [[ -n ${_comps[git]} && "$(fnm current)" == "$(node -v)" ]]
'
