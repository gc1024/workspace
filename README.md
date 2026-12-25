# Workspace

一个用 Docker Compose 启动的 Ubuntu 24.04 开发环境。默认以 root 进入 Zsh，代码保存在宿主机。镜像内已有 Git、GitHub CLI、Go、Python、uv、Node.js、fnm、npm、pnpm、Claude Code 和 Codex CLI。

## 启动

在装有 Docker 和 Compose v2 的机器上，准备好 [compose.yaml](compose.yaml)。以下三种镜像来源任选其一。

- 已有离线镜像包时，先执行 `docker load -i dist/workspace-linux-amd64.tar.gz`。该包仅适用于 Linux AMD64 容器。
- 阿里云已有正式版本时，只需下载 Compose 文件。第一次启动会自动拉取 `registry.cn-hangzhou.aliyuncs.com/georgechen1024/workspace:stable`。私有镜像需要先在宿主机执行 `docker login registry.cn-hangzhou.aliyuncs.com`。
- 尚未发布时，在本仓库根目录执行 `docker build -t registry.cn-hangzhou.aliyuncs.com/georgechen1024/workspace:stable .`。支持 AMD64 和 ARM64。

在 Compose 文件所在目录运行：

```sh
docker compose up -d
docker compose exec workspace workspace doctor
docker compose exec workspace zsh
```

容器在后台常驻，退出 Zsh 不会停止容器。直接用 `docker run -it --rm registry.cn-hangzhou.aliyuncs.com/georgechen1024/workspace:stable` 也能进入 Zsh，但不会挂载 Compose 中的项目和数据卷。

## 配置与授权

所有日常设置集中在 [compose.yaml](compose.yaml)。按需修改 `environment` 中的时区、Git 提交姓名和邮箱等字段，保存后执行 `docker compose up -d`。不需要配置 UID、GID 或单独的环境文件。

### GitHub

1. 创建 [Fine-grained personal access token](https://github.com/settings/personal-access-tokens/new)，选择要访问的仓库并设置有效期。只拉取代码时给 Contents 只读权限，需要推送时才给读写权限。要创建 PR，可另外给 Pull requests 读写权限。
2. Compose 默认读取宿主机的 `GH_TOKEN`。也可以在**不提交到 Git 的本地 Compose 副本**里直接写 `GH_TOKEN: "你的令牌"`。留空时仍可使用公开仓库。
3. 在容器内使用 HTTPS 地址，如 `git clone https://github.com/OWNER/REPO.git`。Git 仅对 github.com 调用 [gh 凭据助手](https://cli.github.com/manual/gh_auth_setup-git)。无需挂载私钥、运行 `gh auth login` 或在远程地址中拼接令牌。Git 的 SSH 地址不会使用该令牌。

令牌权限由 GitHub 控制。容器内的 AI、项目脚本和有权查看 Docker 容器配置的人都能读取环境变量。请只在可信项目中注入令牌，不要公开带有真实令牌的 Compose 文件、`docker compose config` 输出或终端历史。切换令牌后重新创建容器，旧令牌应在 GitHub 撤销。

### AI 工具

首次进入容器后，按需登录：

```sh
claude auth login
codex login --device-auth
```

跟随提示在宿主机浏览器完成授权。如果账号未启用设备码登录，请参考 [Codex 登录说明](https://developers.openai.com/codex/auth/)。[Claude Code 配置](https://code.claude.com/docs/en/devcontainer)和 Codex 配置分别保存在独立卷中。换机后默认重新登录。

### 全局技能

镜像预装 [UI/UX Pro Max](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill) 的原型设计技能（包含离线数据和搜索脚本），以及 [Superpowers](https://github.com/obra/superpowers) 的 15 个开发技能。进入任意项目，启动新会话即可使用。以下是几个例子。

| 用途 | Codex CLI | Claude Code |
| --- | --- | --- |
| 设计产品原型 | `$ui-ux-pro-max` | `/ui-ux-pro-max` |
| 梳理需求 | `$brainstorming` | `/brainstorming` |
| 编写实现计划 | `$writing-plans` | `/writing-plans` |
| 测试驱动开发 | `$test-driven-development` | `/test-driven-development` |
| 定位问题 | `$systematic-debugging` | `/systematic-debugging` |

[安装脚本](scripts/install-skills.sh) 固定两个仓库的提交和校验值，保留技能依赖和许可证。这里只安装技能，不启用插件额外的启动钩子。容器每次启动时，将 `/opt/workspace/skills` 里的各项链接到 Codex 的 `~/.agents/skills` 和 Claude Code 的 `~/.claude/skills`，无需联网下载。已有同名目录和链接会保留。若之前手动安装过同名技能，请检查实际使用的版本。

## 日常开发

- **自检** 在容器内执行 `workspace doctor`，检查工具版本、技能、凭据配置和数据卷。未登录或缺少独立挂载时只给出提示。该命令不会打印令牌或向服务端验证登录。
- **终端会话** 用 `tmux new -s dev` 启动，按 Ctrl+B 再按 D 暂离，执行 `tmux attach -t dev` 恢复。容器停止后会话结束。
- **Zsh 快捷键** 在交互终端中，Ctrl+R 搜索历史，Ctrl+T 选文件，Alt+C 进入目录，输入 `**` 再按 Tab 可触发模糊补全。按右方向键接受历史建议。
- **别名** 用 `ws` 返回项目根目录，`ports` 查看监听端口，`ll` 查看文件，`..` 返回上级目录，`py`、`cx` 和 `cld` 分别启动 Python、Codex 和 Claude Code。
- **系统工具** 包含 fzf、tree、htop、zip、file、patch、rsync、ip、ss、ping、lsof、nc 和 bubblewrap。

- **Python** 预装 3.13。在项目中用 `uv python pin 3.12` 选择版本，`uv sync` 恢复依赖，`uv run python -V` 检查项目解释器。直接运行 `python` 使用当前 PATH 中的解释器。
- **Node.js** 预装 24。首次使用其他版本先运行 `fnm install 22`，在项目目录放置 `.node-version` 或 `.nvmrc`，以后在交互式 Zsh 中进入目录就会切换。可用 `fnm default 22` 修改交互式默认版本。非交互命令可用 `fnm exec --using=22 node -v`。
- **Go** 预装 1.26。直接使用 `go mod download`、`go test ./...` 等命令。需要 CGO 或原生扩展时，可自行执行 `apt-get update && apt-get install -y build-essential`。手动安装的系统包在重建后会消失，长期依赖可加入 Dockerfile。
- **端口** 在 Compose 中取消所需端口的注释，让开发服务器在容器内监听 `0.0.0.0`。示例端口仅绑定在宿主机的回环地址上。

## 数据与更新

默认将宿主机 `./projects` 挂到 `/workspace`。可以替换为已有的代码目录。Linux 上新文件通常属于 root。如果 Git 提示仓库所有者不同，在确认目录可信后，可针对单个仓库执行 `git config --global --add safe.directory /workspace/项目名`。

命名卷保存 AI 登录和会话、Zsh 历史、额外的语言版本及依赖缓存。新增的 `local-bin` 和 `go-bin` 卷保留 `uv tool install` 的命令入口和 `go install` 安装的程序。旧容器首次升级前，如这两个目录已有自装工具，请先备份或记录清单，重建后按需恢复。它们只存在于当前 Docker 主机。使用 `docker compose down` 会保留卷，**加上 `-v` 会删除这些卷**。不要把整个宿主机主目录或 Docker Socket 挂入工作容器。

更新已发布的镜像：

```sh
docker compose pull
docker compose up -d
```

## 手动发布到阿里云

在装有 Git、Bash 和 Docker Buildx 的宿主机上执行。构建器需要能执行 Linux AMD64 和 ARM64 程序，例如已配置 QEMU 的 Docker Desktop 或多架构原生节点。首次使用先登录阿里云镜像仓库，后续发布只需运行脚本。

```sh
docker login registry.cn-hangzhou.aliyuncs.com
./scripts/publish.sh
```

### 仅本次构建使用代理

如果 VPN 客户端提供 HTTP 或 Mixed 端口，在命令行传入一个代理地址。例如将下面的 `端口号` 替换成客户端显示的数字。

```sh
./scripts/publish.sh --proxy localhost:端口号
```

- 默认按 HTTP 代理处理，也接受 `http://主机:端口` 或 `https://主机:端口`。不支持纯 SOCKS5 端口或含用户名密码的地址。
- Mac 上的 Git 和 Buildx 客户端使用宿主机地址。对于本机回环地址，脚本会给 BuildKit 和 Dockerfile 的下载步骤改用 `host.docker.internal`。请确保 Docker Desktop 能访问该端口。首次拉取 BuildKit 自身的镜像由 Docker 引擎负责，若卡在 `booting buildkit`，请检查 Docker Desktop 的代理设置。
- 代理模式使用独立构建器 `workspace-publish-proxy`，成功或失败后都会移除它并保留构建缓存。请勿同时指定 `BUILDX_BUILDER`。若进程被强制结束且构建器残留，确认没有正在进行的发布后执行 `docker buildx rm --keep-state workspace-publish-proxy`。
- 脚本不会把代理地址写入项目配置或镜像运行环境。不传 `--proxy` 时沿用原有构建器和系统网络设置。

如果 APT 报 `Could not connect to host.docker.internal`，先确认 Mac 上的代理仍在运行，且 Docker Desktop 能访问该端口。如果网络允许直接访问 Ubuntu 官方源，可仅让这三个软件源直连，保留 Docker Hub、GitHub 和其他下载的代理。

```sh
./scripts/publish.sh --proxy localhost:端口号 --apt-direct
```

`--apt-direct` 只在构建步骤中绕过 `archive.ubuntu.com`、`security.ubuntu.com` 和 `ports.ubuntu.com`。默认不会绕过代理。APT 索引和下载包按架构存放在 BuildKit 缓存中，重试时可复用，缓存不会打进镜像。

### 发布版本

[发布脚本](scripts/publish.sh) 从 `origin` 拉取分支和标签，通过 Buildx 同时构建 `linux/amd64` 和 `linux/arm64`，两个架构都通过离线冒烟测试后再推送到 `registry.cn-hangzhou.aliyuncs.com/georgechen1024/workspace:<版本>`。成功后终端会输出可直接填入 Compose 的完整镜像名。

发布脚本默认使用 Docker 格式的多架构清单，仅推送 AMD64 和 ARM64 两个镜像。脚本已关闭构建来源证明（provenance）和软件物料清单（SBOM），无需额外设置环境变量。

| 构建时的 Git 状态 | 镜像版本示例 |
| --- | --- |
| 当前分支为 `main`，且最新标签指向待构建提交 | `v1.2.0` |
| `main` 没有标签，或最新标签指向其他提交 | `a1b2c3d` |
| 其他分支或分离 HEAD，即使提交带标签 | `a1b2c3d` |

只有 `main` 且最新标签匹配时才同时更新 Compose 默认使用的 `stable`。其他构建只推短提交号。如需部署开发版，请将 Compose 的 `image` 改为脚本输出的完整地址。脚本默认创建或复用 `workspace-publish` 构建器，可设置 `BUILDX_BUILDER` 指向已有构建器。

最新标签按 Git 的创建时间排序。附注标签使用打标签时间，轻量标签使用提交时间，时间相同时按版本号取较大者。短提交号由 `git rev-parse --short` 生成。

脚本只打包已提交的文件，**首次发布前请先提交 Dockerfile、.dockerignore、scripts、config 和 tests 等构建文件**。如果远程同名分支领先，就构建远程最新提交。如果本地领先或没有远程同名分支，就构建本地提交。双方历史分叉时会停止。脚本不会切换分支、合并代码或把本地提交推送到 Git。

运行 `bash tests/publish.sh` 可用临时 Git 仓库和模拟 Docker 命令离线验证发布规则。

## 构建与验证

[安装脚本](scripts/install-tools.sh) 固定工具版本和下载校验值。Dockerfile 的 `verified` 阶段在临时用户目录中运行 `tests/smoke.sh`，失败时构建终止。可用下列命令执行离线冒烟测试：

```sh
docker run --rm -i --network none registry.cn-hangzhou.aliyuncs.com/georgechen1024/workspace:stable bash -s < tests/smoke.sh
```

[GitHub Actions](.github/workflows/image.yml) 在 AMD64 和 ARM64 原生运行器上分别构建和测试，并验证发布脚本。CI 只做验证，正式发布由宿主机的 `./scripts/publish.sh` 完成。
