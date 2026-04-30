FROM ubuntu:26.04

ENV DEBIAN_FRONTEND=noninteractive
ENV RUNNER_HOME=/home/github/actions-runner

RUN apt-get update && \
    apt-get install -y \
    curl \
    git \
    jq \
    ca-certificates \
    unzip \
    iputils-ping \
    libicu66 \
    dos2unix \
    && rm -rf /var/lib/apt/lists/*

# Create non-root runner user
RUN useradd -m -d /home/github -s /bin/bash github

WORKDIR /home/github

#DOWNLOAD ARM64 RUNNER
RUN curl -L -o actions-runner.tar.gz \
    https://github.com/actions/runner/releases/download/v2.316.1/actions-runner-linux-arm64-2.316.1.tar.gz && \
    tar xzf actions-runner.tar.gz && \
    rm actions-runner.tar.gz

# Install runner dependencies
RUN ./bin/installdependencies.sh

# Copy scripts
COPY config.sh run.sh env.sh ./

RUN dos2unix config.sh run.sh env.sh && \
    chmod +x config.sh run.sh env.sh && \
    chown -R github:github /home/github

USER github

ENTRYPOINT ["./run.sh"]
