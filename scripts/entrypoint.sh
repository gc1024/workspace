#!/usr/bin/env bash
set -euo pipefail

if [[ -n ${GIT_USER_NAME:-} ]]; then git config --global user.name "$GIT_USER_NAME"; fi
if [[ -n ${GIT_USER_EMAIL:-} ]]; then git config --global user.email "$GIT_USER_EMAIL"; fi

mkdir -p "$CLAUDE_CONFIG_DIR" "$CODEX_HOME"

# Claude's volume can predate this image. Link missing skills on every start
# without overwriting user installations, including custom symlinks.
for dir in "$HOME/.agents/skills" "$CLAUDE_CONFIG_DIR/skills"; do
    mkdir -p "$dir"
    for skill in /opt/workspace/skills/*; do
        link="$dir/${skill##*/}"
        if [[ ! -e $link && ! -L $link ]]; then
            ln -s "$skill" "$link"
        fi
    done
done

# Keep the bundled Node outside the volume. Reconcile its fnm link on upgrades
# without disturbing other downloaded versions or a user-selected default.
version=$(/opt/node/bin/node --version)
bundled="$FNM_DIR/node-versions/$version"
mkdir -p "$bundled" "$FNM_DIR/aliases"
for link in "$FNM_DIR"/node-versions/*/installation; do
    if [[ $(readlink "$link" || :) == /opt/node && $link != "$bundled/installation" ]]; then
        unlink "$link"
        rmdir "${link%/*}" 2>/dev/null || true
    fi
done
if [[ ! -e $bundled/installation ]]; then ln -s /opt/node "$bundled/installation"; fi
if [[ ! -x $FNM_DIR/aliases/default/bin/node ]]; then
    ln -sfn "$bundled/installation" "$FNM_DIR/aliases/default"
fi

exec "$@"
