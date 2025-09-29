#!/bin/bash

# Load environment variables from .env file
export $(grep -v '^#' .env | xargs)

# deploy token using token factory
forge script script/SetWhitelistCreator.s.sol \
--private-key $MAINNET_DEPLOYER_PK \
--rpc-url $MAINNET_RPC_URL \
--broadcast