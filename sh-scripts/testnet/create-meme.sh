#!/bin/bash

# Load environment variables from .env file
export $(grep -v '^#' .env | xargs)

# deploy token using token factory
forge script script/CreateMeme.s.sol \
--private-key $TESTNET_DEPLOYER_PK \
--rpc-url $TESTNET_RPC_URL \
--legacy \
--broadcast