# syntax=docker/dockerfile:1
FROM ubuntu:24.04 AS runtime

ENV HOME=/root LANG=C.UTF-8 SHELL=/bin/zsh \
    FNM_DIR=/root/.local/share/fnm \
    CLAUDE_CONFIG_DIR=/root/.claude CODEX_HOME=/root/.codex \
    DISABLE_AUTOUPDATER=1 \
    PATH=/root/.local/bin:/root/go/bin:/usr/local/go/bin:/opt/python/bin:/opt/node/bin:${PATH}

# Keep partial downloads between builds, with separate locks for each architecture.
ARG TARGETARCH
RUN --mount=type=cache,id=noble-lists-${TARGETARCH},target=/var/lib/apt/lists,sharing=locked \
    --mount=type=cache,id=noble-archives-${TARGETARCH},target=/var/cache/apt/archives,sharing=locked \
    echo 'path-include=/usr/share/doc/fzf/examples/*.zsh' > /etc/dpkg/dpkg.cfg.d/zz-fzf \
    && mv /etc/apt/apt.conf.d/docker-clean /tmp/docker-clean \
    && printf '%s\n' 'Acquire::Retries "5";' 'Acquire::http::Pipeline-Depth "0";' > /etc/apt/apt.conf.d/99workspace-build \
    && apt-get --error-on=any update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates curl git openssh-client zsh unzip xz-utils less jq ripgrep vim-tiny make procps tzdata \
        tmux fzf tree htop zip file patch rsync iproute2 iputils-ping lsof netcat-openbsd bubblewrap \
    && rm /etc/apt/apt.conf.d/99workspace-build \
    && mv /tmp/docker-clean /etc/apt/apt.conf.d/docker-clean \
    && usermod -s /bin/zsh root \
    && git config --system credential.https://github.com.helper '!gh auth git-credential'

RUN --mount=type=bind,source=scripts/install-tools.sh,target=/tmp/install-tools.sh bash /tmp/install-tools.sh
RUN --mount=type=bind,source=scripts/install-zsh.sh,target=/tmp/install-zsh.sh bash /tmp/install-zsh.sh
RUN --mount=type=bind,source=scripts/install-skills.sh,target=/tmp/install-skills.sh bash /tmp/install-skills.sh
COPY config/zshrc /root/.zshrc
COPY --chmod=755 scripts/entrypoint.sh /usr/local/bin/workspace-entrypoint
COPY --chmod=755 scripts/workspace /usr/local/bin/workspace

WORKDIR /workspace
ENTRYPOINT ["/usr/local/bin/workspace-entrypoint"]
CMD ["zsh"]

# Test the actual entrypoint offline, with a disposable home for CLI state.
FROM runtime AS verified
RUN --network=none \
    --mount=type=bind,from=runtime,source=/root,target=/image-root \
    --mount=type=tmpfs,target=/root \
    --mount=type=tmpfs,target=/tmp \
    --mount=type=bind,source=tests/smoke.sh,target=/smoke.sh \
    cp -a /image-root/. /root/ && workspace-entrypoint bash /smoke.sh
