#!/bin/bash

# Load environment variables from .env file
export $(grep -v '^#' .env | xargs)

forge create src/PumpToken.sol:PumpToken \
--rpc-url $MAINNET_RPC_URL \
--private-key $MAINNET_DEPLOYER_PK \
--legacy