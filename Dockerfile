FROM ghcr.io/actions/actions-runner:2.338.2

RUN sudo apt update -y && \
  sudo apt install -y curl make bash jq python3 git util-linux ca-certificates

# Keep the shared default compatible; the Mekong profile supplies Node 24 / pnpm 11.
ARG NODE_VERSION=22.23.4
ARG PNPM_VERSION=10.28.1
RUN curl --fail --location --retry 3 "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-x64.tar.gz" -o /tmp/node.tar.gz && \
  curl --fail --location --retry 3 "https://nodejs.org/dist/v${NODE_VERSION}/SHASUMS256.txt" -o /tmp/node-checksums && \
  awk -v file="node-v${NODE_VERSION}-linux-x64.tar.gz" '$2 == file {print $1 "  /tmp/node.tar.gz"}' /tmp/node-checksums > /tmp/node.sha256 && \
  test -s /tmp/node.sha256 && sha256sum -c /tmp/node.sha256 && \
  sudo tar -xzf /tmp/node.tar.gz --strip-components=1 -C /usr/local && \
  rm /tmp/node.tar.gz /tmp/node-checksums /tmp/node.sha256 && \
  sudo npm install -g "pnpm@${PNPM_VERSION}" && \
  sudo mkdir -p /home/runner/.npm /home/runner/.config /home/runner/.cache && \
  sudo chown -R runner:runner /home/runner/.npm /home/runner/.config /home/runner/.cache

# Install Playwright system dependencies (for Chromium)
# 只装 OS 级依赖（libglib, libnss, libatk 等），不装浏览器二进制
# 浏览器二进制由各项目 CI 中 `playwright install chromium` 按版本安装
RUN npx -y playwright install-deps chromium

# Install MinIO Client (for CI cache)
# dl.min.io 已停止分发社区版 mc（返回 410），改用 GitHub release 固定版本并校验 sha256
ARG MC_VERSION=RELEASE.2025-08-13T08-35-41Z
ARG MC_SHA256=01f866e9c5f9b87c2b09116fa5d7c06695b106242d829a8bb32990c00312e891
RUN curl -fsSL "https://github.com/minio/mc/releases/download/${MC_VERSION}/mc.linux-amd64.${MC_VERSION}" -o mc && \
  echo "${MC_SHA256}  mc" | sha256sum -c - && \
  chmod a+x mc && \
  sudo mv mc /usr/local/bin/

# CLI tools are part of the image, so cache hits never need a bootstrap download.
ARG BUILDX_VERSION=v0.38.1
ARG COMPOSE_VERSION=v5.8.1
RUN mkdir -p /home/runner/.docker/cli-plugins && \
  curl --fail --location --retry 3 "https://github.com/docker/buildx/releases/download/${BUILDX_VERSION}/buildx-${BUILDX_VERSION}.linux-amd64" -o /tmp/buildx-${BUILDX_VERSION}.linux-amd64 && \
  curl --fail --location --retry 3 "https://github.com/docker/buildx/releases/download/${BUILDX_VERSION}/checksums.txt" -o /tmp/buildx-checksums && \
  cd /tmp && grep " [*]buildx-${BUILDX_VERSION}.linux-amd64$" buildx-checksums | sha256sum -c - && \
  mv buildx-${BUILDX_VERSION}.linux-amd64 /home/runner/.docker/cli-plugins/docker-buildx && \
  curl --fail --location --retry 3 "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-linux-x86_64" -o docker-compose-linux-x86_64 && \
  curl --fail --location --retry 3 "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-linux-x86_64.sha256" -o compose.sha256 && \
  sha256sum -c compose.sha256 && \
  mv docker-compose-linux-x86_64 /home/runner/.docker/cli-plugins/docker-compose && \
  chmod 755 /home/runner/.docker/cli-plugins/docker-* && \
  rm buildx-checksums compose.sha256

RUN node --version && pnpm --version && docker buildx version && docker compose version && python3 --version
