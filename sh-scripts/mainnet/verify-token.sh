#!/bin/bash

# Load environment variables from .env file
export $(grep -v '^#' .env | xargs)

forge verify-contract 0xdD29B0E7a2D29c8Fa53527460fFB389C8537e886 src/MemeToken.sol:MemeToken \
--etherscan-api-key $MAINNET_API_KEY \
--verifier-url $MAINNET_VERIFY_URL