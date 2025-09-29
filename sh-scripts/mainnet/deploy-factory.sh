#!/bin/bash

# Load environment variables from .env file
export $(grep -v '^#' .env | xargs)

forge script script/DeployFactory.s.sol \
--rpc-url $MAINNET_RPC_URL \
--private-key $MAINNET_DEPLOYER_PK \
--broadcast
