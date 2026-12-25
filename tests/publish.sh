#!/usr/bin/env bash
# Only local Git repositories and a fake Docker CLI are used.
set -euo pipefail

cd "$(dirname "$0")/.."
fixture=$(mktemp -d)
trap 'rm -r -- "$fixture"' EXIT
export fixture PATH="$fixture:$PATH" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_COMMITTER_NAME=Test
export GIT_AUTHOR_EMAIL=test@example.org GIT_COMMITTER_EMAIL=test@example.org
unset BUILDX_BUILDER
image=registry.cn-hangzhou.aliyuncs.com/georgechen1024/workspace

cat > "$fixture/docker" <<'DOCKER'
#!/usr/bin/env bash
set -eu
echo "$*" >> "$fixture/calls"
if [[ -n ${EXPECT_PROXY:-} ]]; then
    [[ $HTTP_PROXY == "$EXPECT_PROXY" && $HTTPS_PROXY == "$EXPECT_PROXY" ]]
    [[ $http_proxy == "$EXPECT_PROXY" && $https_proxy == "$EXPECT_PROXY" ]]
fi
case "$1 $2" in
    'buildx inspect') [[ -f $fixture/builder ]] ;;
    'buildx create') touch "$fixture/builder" ;;
    'buildx rm') [[ $* == 'buildx rm --keep-state workspace-publish-proxy' ]] ;;
    'buildx build')
        cat > "$fixture/context.tar"
        exit "${FAIL_BUILD:-0}"
        ;;
    *) echo "Unexpected Docker invocation" >&2; exit 1 ;;
esac
DOCKER
chmod +x "$fixture/docker"

source_repo=$fixture/origin
git init -q -b main "$source_repo"
mkdir "$source_repo/scripts"
cp scripts/publish.sh "$source_repo/scripts/"
echo 'FROM scratch AS verified' > "$source_repo/Dockerfile"
git -C "$source_repo" add .
git -C "$source_repo" commit -qm initial
git -C "$source_repo" branch feature
git clone -q "$source_repo" "$fixture/client"
cd "$fixture/client"

check_publish() {
    local version=$1 builder=${BUILDX_BUILDER:-workspace-publish}
    local tags="-t $image:$version"
    if [[ ${2:-} == release ]]; then tags+=" -t $image:stable"; fi
    {
        if [[ -z ${BUILDX_BUILDER:-} ]]; then
            echo "buildx inspect $builder"
            if [[ ! -f $fixture/builder ]]; then
                echo "buildx create --name $builder --driver docker-container"
            fi
        fi
        echo "buildx build --builder $builder --platform linux/amd64,linux/arm64 --target verified --no-cache-filter verified $tags --provenance=false --sbom=false --output type=registry,oci-mediatypes=false -"
    } > "$fixture/expected"
    : > "$fixture/calls"
    ./scripts/publish.sh
    diff -u "$fixture/expected" "$fixture/calls"
    git -C "$source_repo" archive HEAD | cmp - "$fixture/context.tar"
}

first=$(git rev-parse --short HEAD)
check_publish "$first"

# The host uses its own loopback. Both BuildKit and RUN need the container address.
check_proxy() {
    local input=$1 host_proxy=$2 container_proxy=$3 status=0
    : > "$fixture/calls"
    local bypass=localhost,127.0.0.1,::1
    shift 3
    if [[ ${1:-} == --apt-direct ]]; then
        bypass+=,archive.ubuntu.com,security.ubuntu.com,ports.ubuntu.com
    fi
    EXPECT_PROXY="$host_proxy" ./scripts/publish.sh --proxy "$input" "$@" || status=$?
    [[ $status == "${FAIL_BUILD:-0}" ]]
    cat > "$fixture/expected" <<EOF
buildx create --name workspace-publish-proxy --driver docker-container --driver-opt env.HTTP_PROXY=$container_proxy --driver-opt env.HTTPS_PROXY=$container_proxy
buildx build --builder workspace-publish-proxy --platform linux/amd64,linux/arm64 --target verified --no-cache-filter verified --build-arg HTTP_PROXY=$container_proxy --build-arg HTTPS_PROXY=$container_proxy --build-arg NO_PROXY=$bypass -t $image:$first --provenance=false --sbom=false --output type=registry,oci-mediatypes=false -
buildx rm --keep-state workspace-publish-proxy
EOF
    diff -u "$fixture/expected" "$fixture/calls"
    git archive HEAD | cmp - "$fixture/context.tar"
}
check_proxy localhost:8123 http://localhost:8123 http://host.docker.internal:8123
check_proxy localhost:8123 http://localhost:8123 http://host.docker.internal:8123 --apt-direct
check_proxy https://proxy.example:8443 https://proxy.example:8443 https://proxy.example:8443
FAIL_BUILD=7 check_proxy http://127.0.0.1:3128 http://127.0.0.1:3128 http://host.docker.internal:3128
: > "$fixture/calls"
if ./scripts/publish.sh --apt-direct 2>/dev/null; then
    echo 'Expected --apt-direct without --proxy to be rejected' >&2
    exit 1
fi
for invalid in '' proxy.example:0 proxy.example:65536 socks5://proxy.example:1080 user:pass@proxy.example:8080; do
    if ./scripts/publish.sh --proxy "$invalid" 2>/dev/null; then
        echo 'Expected invalid proxy to be rejected' >&2
        exit 1
    fi
done
[[ ! -s $fixture/calls ]]
check_publish "$first"
git -C "$source_repo" tag v1.0.0
check_publish v1.0.0 release
git switch -q feature
check_publish "$first"
git switch -q --detach
BUILDX_BUILDER=custom check_publish "$first"
git switch -q main

# Remote advances while the local checkout has staged and untracked edits.
echo '# local' >> Dockerfile
git add Dockerfile
echo secret > local-only
echo '# upstream' >> "$source_repo/Dockerfile"
git -C "$source_repo" commit -qam next
check_publish "$(git -C "$source_repo" rev-parse --short HEAD)"
git -C "$source_repo" tag -a v1.1.0 -m release
check_publish v1.1.0 release
[[ $(git rev-parse --short HEAD) == "$first" && $(cat local-only) == secret ]]
grep -q '# local' Dockerfile
git diff --cached --name-only | grep -qx Dockerfile

: > "$fixture/calls"
if FAIL_BUILD=1 ./scripts/publish.sh > "$fixture/failure.log"; then
    echo 'Expected build failure to abort publication' >&2
    exit 1
fi
diff -u "$fixture/expected" "$fixture/calls"
if grep -Eq '已推送|已更新' "$fixture/failure.log"; then
    echo 'Failed build reported success' >&2
    exit 1
fi

# An older tag on main must not win over a newer tag on another commit.
git -C "$source_repo" tag -a v2.0.0 -m other feature
check_publish "$(git -C "$source_repo" rev-parse --short HEAD)"

# A conflicting local commit must never cause a build or a push.
git commit -qm 'local change'
: > "$fixture/calls"
if ./scripts/publish.sh; then
    echo 'Expected diverged histories to abort publication' >&2
    exit 1
fi
[[ ! -s $fixture/calls ]]
echo 'Publish tests passed'
