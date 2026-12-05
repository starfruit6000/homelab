FROM mcr.microsoft.com/devcontainers/base:trixie AS base

USER root
RUN apt-get update \
    && apt-get install -y --no-install-recommends tmux \
    && rm -rf /var/lib/apt/lists/*

USER vscode
ENV HOME=/home/vscode
ENV PATH="/home/vscode/.local/bin:${PATH}"

FROM base AS development

RUN curl -fsSL https://chatgpt.com/codex/install.sh -o /tmp/install-codex.sh \
    && CODEX_NON_INTERACTIVE=1 sh /tmp/install-codex.sh \
    && rm /tmp/install-codex.sh \
    && codex --version

ENV PATH="/home/vscode/.opencode/bin:${PATH}"

RUN curl -fsSL https://opencode.ai/v2/install -o /tmp/install-opencode.sh \
    && bash /tmp/install-opencode.sh --version 2.3.2 --no-modify-path \
    && rm /tmp/install-opencode.sh \
    && opencode --version

RUN curl -LsSf https://astral.sh/uv/install.sh | sh
RUN uv tool install specify-cli --from git+https://github.com/github/spec-kit.git@v1.4.2
