#!/usr/bin/env bash
set -euo pipefail

# Fetch pinned snapshots without keeping Git history, tests or unused plugins.
archive=$(mktemp)
trap 'rm -f "$archive"' EXIT
install_snapshot() {
    local repo=$1 commit=$2 sha256=$3 dest=$4
    shift 4
    curl -fsSL --retry 3 "https://codeload.github.com/$repo/tar.gz/$commit" -o "$archive"
    echo "$sha256  $archive" | sha256sum --check --quiet
    mkdir -p "$dest"
    local prefix="${repo##*/}-$commit/"
    tar -xzf "$archive" -C "$dest" --strip-components=1 --exclude=tests --exclude=test-data --exclude=README.md \
        "${@/#/$prefix}"
}

omz="$HOME/.oh-my-zsh"
install_snapshot ohmyzsh/ohmyzsh 85eb471f60886ff4344dc7ede65b247640ccb287 \
    ce7c42a5ae3fdc5fc5942e2eb5cd6934c8263932bd0ce7ea56058285c5faa721 \
    "$omz" LICENSE.txt oh-my-zsh.sh lib tools themes/robbyrussell.zsh-theme \
    plugins/git plugins/gh plugins/uv
install_snapshot zsh-users/zsh-autosuggestions 85919cd1ffa7d2d5412f6d3fe437ebdbeeec4fc5 \
    20665e469e720e674964a66854d5534b9af78cdfd438512746ecd1ade8e819ce \
    "$omz/custom/plugins/zsh-autosuggestions" LICENSE zsh-autosuggestions{,.plugin}.zsh
install_snapshot zsh-users/zsh-syntax-highlighting 0c549153c86faeac6078497c9c34a4abb11da001 \
    f33aa1b86af4411e517c2acfff02b56fdf94e873ca5c95687f0f5b65ef7dc871 \
    "$omz/custom/plugins/zsh-syntax-highlighting" COPYING.md .version .revision-hash \
    highlighters zsh-syntax-highlighting{,.plugin}.zsh
