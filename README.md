# github-runner

36node 共享 GitHub Actions runner，基于 actions-runner 2.338.2，仅构建 linux/amd64。

| Profile | Node | pnpm | 镜像标签 |
| --- | --- | --- | --- |
| default | 22.23.4 | 10.28.1 | `pr-N` / `vX.Y.Z` / `latest` |
| mekong | 24.20.0 | 11.24.0 | `pr-N-mekong` / `vX.Y.Z-mekong` / `latest-mekong` |

统一镜像地址为 `harbor.36node.com/36node/github-runner`。部署固定 digest，避免共享 `latest` 更新影响其他项目。

镜像预装 Node、pnpm、Python 3、Git、flock、Docker Buildx 0.38.1、Compose 5.8.1、MinIO client 与 Chromium 系统依赖。Node、Buildx、Compose、mc 下载校验 SHA-256；浏览器由各项目按需安装。

Action archive、Git object、pnpm store 的跨 job 缓存依赖 ARC 挂载 PVC，不能只通过镜像内目录实现。仓库和私有凭证不写入镜像；内网 npm/Turbo 地址由 runner 部署环境配置。

本地构建 Mekong profile：

```sh
docker buildx build --platform linux/amd64 --build-arg NODE_VERSION=24.20.0 --build-arg PNPM_VERSION=11.24.0 -t github-runner:mekong .
```

### Release image promotion

CI builds both profiles, runs the published images to check Node and pnpm versions,
and uploads a digest record for each profile. Release waits for a successful
`ci.yml` main push at the exact release SHA, downloads records from that run and
attempt, and promotes the existing digests to `vX.Y.Z` / `vX.Y.Z-mekong`.
It does not rebuild images. Only the latest GitHub release updates `latest` and
`latest-mekong`; an existing version with a different digest is rejected.

Records expire after 90 days. Missing records, failed CI, or registry errors stop
publication. For recovery, rerun **all** CI jobs at the release commit to produce
both records for the same attempt, then rerun the release workflow. Releases from
before this workflow do not have records and cannot be promoted through it.

Validate release tooling with `node --test .github/scripts/*.test.cjs`.
