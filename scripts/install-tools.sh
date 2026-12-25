#!/usr/bin/env bash
set -euo pipefail

case "$(dpkg --print-architecture)" in
    amd64) arch=amd64; cpu=x86_64; node=x64; fnm=linux ;;
    arm64) arch=arm64; cpu=aarch64; node=arm64; fnm=arm64 ;;
    *) echo "Unsupported architecture" >&2; exit 1 ;;
esac

# Every download is pinned. Arguments are URL, amd64 SHA-256 and optional arm64 SHA-256.
archive=$(mktemp)
trap 'rm -f "$archive"' EXIT
fetch() {
    local digest=$2
    if [[ $arch == arm64 ]]; then digest=${3:-$2}; fi
    curl --fail --silent --show-error --location --retry 3 "$1" -o "$archive"
    echo "$digest  $archive" | sha256sum --check --quiet
}

fetch "https://go.dev/dl/go1.26.12.linux-$arch.tar.gz" \
    625e6b3f7170876645a980a9c5813c1bba8b3182ba2d06f002b8dcbb599b9f1f \
    f9d17b1a3568a74cf5ff519f43de64dd6b90460fb0fc875324b3df8aba991428
tar -xzf "$archive" -C /usr/local --exclude=go/test --exclude=go/doc

fetch "https://github.com/astral-sh/uv/releases/download/0.14.0/uv-$cpu-unknown-linux-gnu.tar.gz" \
    5ef099434875a9c9178db4c6d058b829f9b0619aaf9258ee38dec848acc216b9 \
    8c02faed8eca1fba99194a9ee56c4795ff78d894bb28559cc2898257d7a88fef
tar -xzf "$archive" -C /usr/local/bin --strip-components=1 "uv-$cpu-unknown-linux-gnu"/{uv,uvx}

fetch "https://github.com/astral-sh/python-build-standalone/releases/download/20261215/cpython-3.13.18%2B20261215-$cpu-unknown-linux-gnu-install_only_stripped.tar.gz" \
    ff74eb4cbfedf13968cb04545b4626bbcd1c05bf976f7dbaa625cb5143ef44b7 \
    6ba18019c976442543df14609e3c8d32943a85dff417900cea3fc9290a61748d
tar -xzf "$archive" -C /opt

fetch "https://github.com/Schniz/fnm/releases/download/v1.39.0/fnm-$fnm.zip" \
    7807664f39d39fc518da1c35ba0181e4b3267603c4b1dedeb4b5fc6ae440a224 \
    4eaff58b2c5bf30d0934027572dd0b5bbb60d2a1af309230b53662d4b1d45599
unzip -q "$archive" fnm -d /usr/local/bin
mkdir -p /usr/local/share/zsh/site-functions
fnm completions --shell zsh > /usr/local/share/zsh/site-functions/_fnm

fetch "https://nodejs.org/dist/v24.24.0/node-v24.24.0-linux-$node.tar.xz" \
    e18f625c59096773a08eabc889e41a9b44a265478ca3ad36441b66f8216dde17 \
    1d72b6c0f94bed300f455af7a57c373b1b899cf6768c51176b336a200db5de31
# fnm reads the version from the parent of the resolved installation path.
mkdir -p /opt/node-versions/v24.24.0/installation /opt/pnpm
ln -s /opt/node-versions/v24.24.0/installation /opt/node
tar -xJf "$archive" -C /opt/node --strip-components=1 --exclude='*/include' --exclude='*/share/doc'

fetch https://registry.npmjs.org/pnpm/-/pnpm-10.32.1.tgz \
    9b943b94bc8f55efb993aad8e44b538e6b091e60a9e4a944dcde869855f233e3
tar -xzf "$archive" -C /opt/pnpm --strip-components=1
ln -s /opt/pnpm/bin/pnpm.cjs /usr/local/bin/pnpm
ln -s /opt/pnpm/bin/pnpx.cjs /usr/local/bin/pnpx

fetch "https://github.com/cli/cli/releases/download/v2.108.0/gh_2.108.0_linux_$arch.tar.gz" \
    09e70fd99387e52be0194131aafbac111d3404970ccc0a936f77654bba5f691e \
    46bb1b078dc84ce817b6a14dc1eeb3e1d7c7e6c16f61a84b73ed8a2f4466df02
tar -xzf "$archive" -C /usr/local/bin --strip-components=2 "gh_2.108.0_linux_$arch/bin/gh"

# Install the platform packages directly, independent of the active fnm version.
fetch "https://registry.npmjs.org/@anthropic-ai/claude-code-linux-$node/-/claude-code-linux-$node-2.1.358.tgz" \
    2da49c7c61ec87f27789f9f2e0cbd40b39a1dffa156f10df74c3e674cd83368a \
    481284aeba50821b2ba3dbd10a9e94e348f85ccc3133b9b8b50ac80123693844
mkdir -p /opt/claude /opt/codex
tar -xzf "$archive" -C /opt/claude --strip-components=1
ln -s /opt/claude/claude /usr/local/bin/claude

fetch "https://registry.npmjs.org/@openai/codex/-/codex-0.180.0-linux-$node.tgz" \
    237ce4730665925c4d49d870daf3a26605a24fdc60987abc939c47085ab44571 \
    c023b0091a4ecbd300f3dccdda38c65b325149569afd3b23878a151ee6372c12
tar -xzf "$archive" -C /opt/codex --strip-components=3 "package/vendor/$cpu-unknown-linux-musl"
ln -s /opt/codex/bin/codex /usr/local/bin/codex
