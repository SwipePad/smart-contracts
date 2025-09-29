#!/bin/bash

# Load environment variables from .env file
export $(grep -v '^#' .env | xargs)

forge verify-contract $TESTNET_FACTORY src/MemeFactory.sol:MemeFactory \
--etherscan-api-key $TESTNET_API_KEY \
--verifier-url $TESTNET_VERIFY_URL