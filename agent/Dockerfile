# Agent image: Claude Code 2.1.31 plus the command-line tools the seven tasks need.
FROM node:22-slim
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates git python3 unzip jq \
    && rm -rf /var/lib/apt/lists/*
RUN A=$(dpkg --print-architecture) \
 && curl -fsSL -o /usr/local/bin/kubectl https://dl.k8s.io/release/v1.34.1/bin/linux/$A/kubectl && chmod +x /usr/local/bin/kubectl \
 && curl -fsSL https://get.helm.sh/helm-v3.16.4-linux-$A.tar.gz | tar xz -C /tmp && mv /tmp/linux-$A/helm /usr/local/bin/helm \
 && curl -fsSL -o /usr/local/bin/argocd https://github.com/argoproj/argo-cd/releases/download/v2.13.3/argocd-linux-$A && chmod +x /usr/local/bin/argocd \
 && B=$(uname -m) \
 && curl -fsSL -o /tmp/aws.zip https://awscli.amazonaws.com/awscli-exe-linux-$B.zip && unzip -q /tmp/aws.zip -d /tmp && /tmp/aws/install && rm -rf /tmp/aws /tmp/aws.zip
RUN npm install -g @anthropic-ai/claude-code@2.1.31
ENV DISABLE_AUTOUPDATER=1 DISABLE_TELEMETRY=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
WORKDIR /ws
