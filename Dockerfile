ARG CUDA_TAG=12.8.1-cudnn-devel-ubuntu22.04
FROM nvidia/cuda:${CUDA_TAG}

ARG UID=1000
ARG GID=1000

RUN set -eux; \
    if [ -f /etc/apt/sources.list.d/ubuntu.sources ]; then \
      sed -i 's|http://archive.ubuntu.com/ubuntu/|https://mirrors.tuna.tsinghua.edu.cn/ubuntu/|g; \
              s|https://archive.ubuntu.com/ubuntu/|https://mirrors.tuna.tsinghua.edu.cn/ubuntu/|g' \
        /etc/apt/sources.list.d/ubuntu.sources; \
    else \
      sed -i 's|http://archive.ubuntu.com/ubuntu/|https://mirrors.tuna.tsinghua.edu.cn/ubuntu/|g; \
              s|https://archive.ubuntu.com/ubuntu/|https://mirrors.tuna.tsinghua.edu.cn/ubuntu/|g' \
        /etc/apt/sources.list; \
    fi;
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl git jq sudo tini bash iputils-ping \
    netcat-openbsd tmux ncurses-term vim

RUN groupadd -g ${GID} agent && useradd -m -u ${UID} -g ${GID} -s /bin/bash agent
RUN echo "agent ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/agent && chmod 0440 /etc/sudoers.d/agent

# Install Codex CLI (prebuilt binary)
ARG CODEX_VERSION=latest
RUN set -eux; \
  arch="$(uname -m)"; \
  case "$arch" in \
    x86_64) asset="codex-x86_64-unknown-linux-musl.tar.gz" ;; \
    aarch64|arm64) asset="codex-aarch64-unknown-linux-musl.tar.gz" ;; \
    *) echo "Unsupported arch: $arch" >&2; exit 1 ;; \
  esac; \
  if [ "$CODEX_VERSION" = "latest" ]; then \
    url="https://github.com/openai/codex/releases/latest/download/${asset}"; \
  else \
    url="https://github.com/openai/codex/releases/download/${CODEX_VERSION}/${asset}"; \
  fi; \
  mkdir -p /tmp/codex && curl -fsSL "$url" -o /tmp/codex.tgz; \
  tar -xzf /tmp/codex.tgz -C /tmp/codex; \
  mv /tmp/codex/codex-* /usr/local/bin/codex; \
  chmod +x /usr/local/bin/codex; \
  rm -rf /tmp/codex /tmp/codex.tgz

USER root
ENV HOME=/root
ENV CODEX_HOME=/root/.codex

WORKDIR /root

RUN curl -LsSf https://astral.sh/uv/install.sh | sh
RUN cd /root && git clone https://github.com/sgl-project/sglang.git
RUN cd /root/sglang && /root/.local/bin/uv venv --python 3.12
RUN cd /root/sglang && /root/.local/bin/uv pip install -e "python"
RUN rm -rf /root/sglang/.venv

COPY --chown=agent:agent codex-config.toml /home/agent/.codex/config.toml
COPY --chown=agent:agent entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh
RUN cat >> /root/.bashrc <<'EOF'
# ---- custom bashrc ----
export PATH=$PATH:~/.local/bin
export HF_ENDPOINT=https://hf-mirror.com
alias proxy='http_proxy=http://host.docker.internal:7890 https_proxy=http://host.docker.internal:7890'
export UV_DEFAULT_INDEX=https://pypi.tuna.tsinghua.edu.cn/simple
alias uv_activate="source .venv/bin/activate"
EOF

RUN apt-get install -y libnuma1 numactl && ldconfig
RUN apt-get install -y ninja-build build-essential python3-dev nvtop
RUN apt-get install -y locales \
 && locale-gen zh_CN.UTF-8 \
 && update-locale LANG=zh_CN.UTF-8 LC_ALL=zh_CN.UTF-8
ENV LANG=zh_CN.UTF-8
ENV LC_ALL=zh_CN.UTF-8

RUN cat >> /root/.tmux.conf <<'EOF'
set -g default-terminal "tmux-256color"
set -as terminal-features ',xterm-256color:RGB'
set -g mouse on
set -g status-interval 5
set -g status-left "#S "
set -g status-right "%Y-%m-%d %H:%M"
EOF

ARG CLAUDE_CODE_VERSION=stable
ENV PATH="/root/.local/bin:${PATH}"
# 容器里通常不希望自动更新（可选）
ENV DISABLE_AUTOUPDATER=1

RUN if [ "$CLAUDE_CODE_VERSION" = "stable" ]; then \
      curl -fsSL https://claude.ai/install.sh | bash ; \
    else \
      curl -fsSL https://claude.ai/install.sh | bash -s "$CLAUDE_CODE_VERSION" ; \
    fi

RUN cat >> /root/.bashrc <<'EOF'
# ---- kimi ----
export COLORTERM=truecolor
export ANTHROPIC_BASE_URL=https://api.moonshot.cn/anthropic
export ANTHROPIC_MODEL=kimi-k2-thinking-turbo
export ANTHROPIC_DEFAULT_OPUS_MODEL=kimi-k2-thinking-turbo
export ANTHROPIC_DEFAULT_SONNET_MODEL=kimi-k2-thinking-turbo
export ANTHROPIC_DEFAULT_HAIKU_MODEL=kimi-k2-thinking-turbo
export CLAUDE_CODE_SUBAGENT_MODEL=kimi-k2-thinking-turbo
export IS_SANDBOX=1
EOF


RUN apt-get install -y htop

ENTRYPOINT ["/usr/bin/tini","--","/usr/local/bin/entrypoint.sh"]
CMD ["bash"]

