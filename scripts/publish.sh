#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
repository=registry.cn-hangzhou.aliyuncs.com/georgechen1024/workspace

usage() {
    echo "用法  $0 [--proxy 主机:端口 [--apt-direct]]"
    echo "      --apt-direct  仅 Ubuntu 软件源绕过代理"
}

proxy_input=
proxy=
apt_direct=false
while (( $# )); do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --apt-direct) apt_direct=true ;;
        --proxy)
            [[ -z $proxy_input && -n ${2:-} ]] || { usage >&2; exit 2; }
            proxy_input=$2
            shift ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done
if [[ $apt_direct == true && -z $proxy_input ]]; then
    usage >&2
    exit 2
fi
if [[ -n $proxy_input ]]; then
    pattern='^(https?://)?([a-zA-Z0-9._-]+|\[[a-fA-F0-9:]+\]):([0-9]{1,5})/?$'
    if [[ ! $proxy_input =~ $pattern ]] || (( 10#${BASH_REMATCH[3]} < 1 || 10#${BASH_REMATCH[3]} > 65535 )); then
        echo '请提供 HTTP 或 Mixed 代理的主机和有效端口，不要包含账号、密码或路径。' >&2
        exit 2
    fi
    if [[ -n ${BUILDX_BUILDER:-} ]]; then
        echo '代理模式需要独立的构建器，请先取消 BUILDX_BUILDER 设置。' >&2
        exit 2
    fi
    scheme=${BASH_REMATCH[1]:-http://}
    host=${BASH_REMATCH[2]}
    port=${BASH_REMATCH[3]}
    # The Docker Desktop host and the BuildKit container have different loopbacks.
    case "$host" in
        localhost|127.*|'[::1]') proxy="${scheme}host.docker.internal:$port" ;;
        host.docker.internal) proxy="$scheme$host:$port"; host=localhost ;;
        *) proxy="$scheme$host:$port" ;;
    esac
    export HTTPS_PROXY="$scheme$host:$port" HTTP_PROXY="$scheme$host:$port"
    export https_proxy="$HTTPS_PROXY" http_proxy="$HTTP_PROXY"
    export NO_PROXY=localhost,127.0.0.1,::1
    export no_proxy="$NO_PROXY"
fi

branch=$(git symbolic-ref --quiet --short HEAD || true)
commit=$(git rev-parse --verify HEAD)

# Fetch without changing the checkout. Build one immutable snapshot even if
# local files change during the build.
git fetch --tags --prune origin
if [[ -n $branch ]] && remote=$(git rev-parse --verify --quiet "refs/remotes/origin/$branch"); then
    if git merge-base --is-ancestor "$commit" "$remote"; then
        commit=$remote
    elif ! git merge-base --is-ancestor "$remote" "$commit"; then
        echo "本地 $branch 与 origin/$branch 已分叉，请先合并或变基再发布。" >&2
        exit 1
    fi
fi

version=$(git rev-parse --short "$commit")
release=false
if [[ $branch == main ]]; then
    # For lightweight tags, Git uses the commit date as the creation date.
    tag=$(git for-each-ref --count=1 --sort=-version:refname --sort=-creatordate \
        --format='%(refname:strip=2)' refs/tags)
    if [[ -n $tag && $(git rev-parse "refs/tags/$tag^{}") == "$commit" ]]; then
        version=$tag
        release=true
    fi
fi

if [[ ! $version =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,127}$ ]]; then
    echo "Git 标签「$version」不能直接作为 Docker 镜像版本，请改用有效标签。" >&2
    exit 1
fi
if ! git cat-file -e "$commit:Dockerfile" 2>/dev/null; then
    echo "提交 $commit 中没有 Dockerfile，请先将构建文件提交到 Git。" >&2
    exit 1
fi

image="$repository:$version"
tags=(-t "$image")
if [[ $release == true && $version != stable ]]; then
    tags+=(-t "$repository:stable")
fi

# Keep the user's selected builder intact. A custom builder may span native nodes.
builder=${BUILDX_BUILDER:-workspace-publish}
build_args=(--platform 'linux/amd64,linux/arm64' --target verified --no-cache-filter verified)
if [[ -n $proxy ]]; then
    builder=workspace-publish-proxy
    build_no_proxy=$NO_PROXY
    if [[ $apt_direct == true ]]; then
        # BuildKit also supplies lowercase no_proxy to APT inside RUN.
        build_no_proxy+=,archive.ubuntu.com,security.ubuntu.com,ports.ubuntu.com
        echo 'Ubuntu 软件源直连，其他构建下载仍使用代理。'
    fi
    # Driver env covers registry requests. Proxy build args cover RUN commands.
    docker buildx create --name "$builder" --driver docker-container \
        --driver-opt "env.HTTP_PROXY=$proxy" --driver-opt "env.HTTPS_PROXY=$proxy" >/dev/null
    trap 'docker buildx rm --keep-state "$builder" >/dev/null || echo "请手动清理构建器 $builder" >&2' EXIT
    build_args+=(--build-arg "HTTP_PROXY=$proxy" --build-arg "HTTPS_PROXY=$proxy"
        --build-arg "NO_PROXY=$build_no_proxy")
elif [[ -z ${BUILDX_BUILDER:-} ]] && ! docker buildx inspect "$builder" >/dev/null 2>&1; then
    docker buildx create --name "$builder" --driver docker-container >/dev/null
fi

printf '构建 %s\n分支 %s，提交 %s（不包含未提交的修改）\n' "$image" "${branch:-HEAD}" "$commit"
# ACR rejects the empty OCI config used by attestation manifests. Publish a
# Docker manifest list containing just the two verified platform images.
git archive --format=tar "$commit" | docker buildx build --builder "$builder" \
    "${build_args[@]}" "${tags[@]}" --provenance=false --sbom=false \
    --output type=registry,oci-mediatypes=false -
printf '已推送 %s\n' "$image"
if [[ $release == true && $version != stable ]]; then
    printf '已更新 %s:stable\n' "$repository"
fi
