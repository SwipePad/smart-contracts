#!/bin/bash

# Load environment variables from .env file
export $(grep -v '^#' .env | xargs)

forge verify-contract $TESTNET_TOKEN_IMPL src/Meme.sol:Meme \
--etherscan-api-key $TESTNET_API_KEY \
--verifier-url $TESTNET_VERIFY_URL