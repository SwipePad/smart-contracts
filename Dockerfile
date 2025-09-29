# Use an official lightweight image with minimal dependencies
FROM ubuntu:20.04

# Set the working directory
WORKDIR /app

# Set non-interactive mode to avoid prompts
ENV DEBIAN_FRONTEND=noninteractive

# Install dependencies
RUN apt-get update

RUN apt-get install -y --no-install-recommends \
    curl \
    ca-certificates \
    build-essential \
    git \
    libssl-dev \
    pkg-config \
    sudo \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Install Foundry and Anvil
RUN curl -L https://foundry.paradigm.xyz | bash
RUN ~/.foundry/bin/foundryup

# Add Foundry binaries to the PATH
ENV PATH="/root/.foundry/bin:${PATH}"

# Expose the default anvil port
EXPOSE 8545

# Command to run when starting the container
CMD ["bash", "-c", "anvil --fork-url $MAINNET_RPC_URL --chain-id $FORK_CHAIN_ID --host 0.0.0.0 --allow-origin *"]
