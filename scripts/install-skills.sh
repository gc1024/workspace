#!/usr/bin/env bash
set -euo pipefail

# Install the same snapshots for both CLIs. The tar archives retain executable
# bits on the Superpowers helper scripts. No plugin hooks run at image startup.
dest=${1:-/opt/workspace}
mkdir -p "$dest/skills" "$dest/licenses"
archive=$(mktemp)
trap 'rm -f "$archive"' EXIT

install_skills() {
    local repo=$1 commit=$2 digest=$3 subdir=$4 strip=$5
    local name=${repo##*/}
    curl -fsSL --retry 3 "https://codeload.github.com/$repo/tar.gz/$commit" -o "$archive"
    echo "$digest  $archive" | sha256sum --check --quiet
    tar -xzf "$archive" -C "$dest/skills" --strip-components="$strip" "$name-$commit/$subdir"
    tar -xOzf "$archive" "$name-$commit/LICENSE" > "$dest/licenses/$name.txt"
}

install_skills nextlevelbuilder/ui-ux-pro-max-skill 5d580c32798bb449a667760551e4aeec8c257093 \
    d55a8a93d234b3a310a25cd4a6752e87016387fe280938d7a908e3af697a78fd \
    .claude/skills/ui-ux-pro-max 3
install_skills obra/superpowers 522986dabe61efd8bee711a6ffe30df679cf6195 \
    b45c9fc95dcee3f1bbad6b102cacc344e75e019aad38ed1452913193a9ce2cd7 \
    skills 2
