# Worldchain Bonding Curve smart contracts

## Development progress

### Core restaking

| **Core restaking features**  | **TO DO** | **In Progress** | PoC | **Refined** | **Audited** |
|------------------------------|-----------|-----------------|-----|-------------|-------------|
| Create Bonding Curve         |           |                 | ✅   |             |             |
| Support Multiple Quote Assets|           |                 | ✅   |             |             |
| Wrapper contract for native quote    |           |                 | ✅   |             |             |
| Exempt creation fee for first token deployment            |           |                 | ✅   |             |             |
| Bonding curve with whitelist rounds            |           |                 | ✅   |             |             |
| Buy / Sell normal mode  |           |                 | ✅   |             |             |
| Buy / Sell in whitelist mode                      |           |                 | ✅   |             |             |
| Limit cap for non-verified wallets                |           |               |  ✅    |             |             |
| Prevent Dex Preemptive Injection           |           |                 | ✅   |             |             |
| Migrate to Worldswap |           |                 |  ✅  |             |             |
| Permit2 Integration          |         |       |  ✅     |             |             |
| Deterministic token address  |         |       |   ✅    |             |             |


## Contracts

### 1. MemeFactory contract

- A universal endpoint to create tokens & their corresponding bonding curve sales

### 2. Meme contract

- Stores the sale status of tokens (price, reserves)
- Handle buys / sells
- Migrate tokens to dex

### 3. Token contract

- ERC20 standard
- Mechanism to prevent adding liquidity to the dex before graduation

### 4. Native wrapper

- Wrapper contract that enables native token (ETH) to be used as quote token in the system

### Deployments

1. Fill .env

```
MAINNET_DEPLOYER_PK=""
MAINNET_RPC_URL=""
MAINNET_API_KEY=""
MAINNET_VERIFY_URL=""
```

2. Run scripts to deploy contracts

```
./sh-scripts/mainnet/deploy-factory.sh
```
## Structure

### MemeFactory.sol

#### Structs

1. `MemeFactory.BondingCurveConfig`:
- Specified for each quote asset.
- Defines the curve math parameters.
- Defines sale amount & total supply of the token.
- Defines the creation fee (in quote asset).

```solidity
struct BondingCurveConfig {
        uint256 creationFee;
        uint256 totalSupply;
        uint256 saleAmount;
        uint256 tokenOffset;
        uint256 nativeOffset;
    }
```

2. `MemeFactory.MemeCreationParams`:
- Parameters to send when creating a bonding curve.
- Defines token metadata (name, symbol).
- Defines whitelist round information.
- Specifies the initial buy amount for the creator (if he wants to buy)
- Specifies which quote asset will be used
- Provides signature data for fee-free creation if needed

```solidity
    struct MemeCreationParams {
        bool usePermit2;
        string name;
        string symbol;
        uint256 tokenId;
        uint256 initialDeposit;
        uint256 whitelistStartTs;
        uint256 whitelistEndTs;
        uint256 expiredBlockNumber;
        address native;
        address creator;
        bytes signature;
        bytes permit2Signature;
        ISignatureTransfer.PermitTransferFrom permit;
    }
```

3. `MemeFactory.InitializationParams`:
- Sent by the contract creator when initializing the factory contract.
- Specifies: dex factory address, fee rates, treasury address.



```solidity
  struct InitializationParams {
        address meme;
        address uniswapV2Factory;
        address migratorAddress;
        address signerAddress;
        address treasury;
        uint256 tradingFeeRate;
        uint256 listingFeeRate;
    }
```

#### Functions

1. Create meme

- Create token and its bonding curve
```solidity
function createMeme(
        MemeCreationParams calldata params
    ) external returns (address token);
```

2. Set curve configuration
- Called by the owner to set curve params for a specific quote asset

```solidity
function setCurveConfiguration(
        address native,
        BondingCurveConfig calldata config
    ) external onlyOwner
```

### Meme.sol (Bonding curve contract)

#### Structs

1. `SaleInfo`

- Stores current bonding curve reserves, whitelist timeframe, status (bonding / graduated) of a token

```solidity
    struct SaleInfo {
        IERC20 native;
        uint256 saleAmount;
        uint256 tokenOffset;
        uint256 nativeOffset;
        uint256 reserveToken;
        uint256 reserveNative;
        uint256 whitelistStartTs;
        uint256 whitelistEndTs;
        address uniswapPair;
        bool launching;
        bool graduated;
    }
```

#### Functions

1. Create meme

- Called by the factory contract to initialize the bonding curve for a token
- Perform validation logic, initialize the sale info struct for the token
- Handle the initial buy for the creator

```solidity
  function createMeme(
        MemeInitializationParams calldata params
    ) external onlyFactory
```

2. Trading functions:
- Support swap exact in / exact out in normal mode and whitelist mode.

```solidity
function whitelistBuyExactIn(
        bool usePermit2,
        address tokenAddress,
        uint256 amountIn,
        uint256 minimumReceive,
        address recipient,
        uint256 id,
        uint256 tokenAllocation,
        uint256 expiredBlockNumber,
        bytes memory signature,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) external returns (uint256 amountToken);
    function whitelistBuyExactOut(
        bool usePermit2,
        address tokenAddress,
        uint256 amountOut,
        uint256 maximumPay,
        address recipient,
        uint256 id,
        uint256 tokenAllocation,
        uint256 expiredBlockNumber,
        bytes memory signature,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) external returns (uint256 amountIn);
    function swapExactIn(
        bool usePermit2,
        address tokenAddress,
        uint256 amountIn,
        uint256 minimumReceive,
        bool isBuyToken,
        address recipient,
        address onBehalfOf,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) external returns (uint256);
    function swapExactOut(
        bool usePermit2,
        address tokenAddress,
        uint256 amountOut,
        uint256 maximumPay,
        bool isBuyToken,
        address recipient,
        address onBehalfOf,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) external returns (uint256);
```

### Native wrapper

#### Functions

In all functions, the quote asset address must be the wrapped ETH address
1. Wrapper function for create meme

```solidity
function createMeme(
        IMemeFactory.MemeCreationParams calldata params
    ) external payable returns (address token)
```

2. Wrapper functions for trading

```solidity
function whitelistBuyExactIn(
        address tokenAddress,
        uint256 minimumReceive,
        address recipient,
        uint256 id,
        uint256 tokenAllocation,
        uint256 expiredBlockNumber,
        bytes memory signature
    ) public payable returns (uint256 amountToken);

function whitelistBuyExactOut(
        address tokenAddress,
        uint256 amountOut,
        address recipient,
        uint256 id,
        uint256 tokenAllocation,
        uint256 expiredBlockNumber,
        bytes memory signature
    ) public payable returns (uint256 amountIn);

function swapExactIn(
        address tokenAddress,
        uint256 amountIn,
        uint256 minimumReceive,
        bool isBuyToken,
        address recipient,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) public payable returns (uint256 amountOut);

function swapExactOut(
        address tokenAddress,
        uint256 amountOut,
        uint256 maximumPay,
        bool isBuyToken,
        address recipient,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) public payable returns (uint256 amountIn);
```


## Permit2 Support

In order to integrate Worldapp, all functions requiring ERC20 transfers in the system ask for Permit2 signature and Permit2 object

Example:

```solidity
function swapExactIn(
        bool usePermit2,
        address tokenAddress,
        uint256 amountIn,
        uint256 minimumReceive,
        bool isBuyToken,
        address recipient,
        address onBehalfOf,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) external returns (uint256);
```

