// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {FullMath} from "./libraries/FullMath.sol";
import {IERC20} from "@openzeppelin/contracts/interfaces/IERC20.sol";
import {IPoolFactory} from "./interfaces/IPoolFactory.sol";
import {IPool} from "./interfaces/IPool.sol";
import {IMemeFactory} from "./interfaces/IMemeFactory.sol";
import {IMeme} from "./interfaces/IMeme.sol";
import {IMemeToken} from "./interfaces/IMemeToken.sol";
import "./MemeWhitelist.sol";
import {ISignatureTransfer} from "./interfaces/ISignatureTransfer.sol";

contract Meme is IMeme, MemeWhitelist, OwnableUpgradeable, UUPSUpgradeable {
    event WhitelistBuy(
        address indexed tokenAddress,
        uint256 id,
        uint256 amountBought
    );
    event Buy(
        address indexed tokenAddress,
        address trader,
        uint256 amountToken,
        uint256 amountNative,
        uint256 reserveToken,
        uint256 reserveNative
    );
    event Sell(
        address indexed tokenAddress,
        address trader,
        uint256 amountToken,
        uint256 amountNative,
        uint256 reserveToken,
        uint256 reserveNative
    );
    event List(
        address indexed tokenAddress,
        uint256 tokenLiquidity,
        uint256 reserveLiquidity,
        address pair
    );
    event BondingCurveEnded(address indexed token);

    event TradingFeeCollected(
        address indexed tokenAddress,
        address native,
        address treasury,
        uint256 totalFee,
        uint256 reserveToken,
        uint256 reserveNative,
        bool isBuy
    );

    event ListingFeeCollected(
        address indexed tokenAddress,
        address native,
        address treasury,
        uint256 totalFee
    );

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
    uint256 public constant MAX_TOKENS = 10;
    uint256 public constant BASIS_POINTS = 10_000;

    IMemeFactory public factory;

    mapping(address => SaleInfo) saleInfo;

    ISignatureTransfer public constant PERMIT2 =
        ISignatureTransfer(0x000000000022D473030F116dDEE9F6B43aC78BA3);

    modifier onlyFactory() {
        require(msg.sender == address(factory), "Only factory");
        _;
    }

    modifier onlyLaunching(address tokenAddress) {
        require(saleInfo[tokenAddress].launching, "Only when launching");
        _;
    }

    modifier onlyNotLaunching(address tokenAddress) {
        require(!saleInfo[tokenAddress].launching, "Only when not launching");
        _;
    }

    modifier onlyWhitelist(address tokenAddress) {
        require(
            saleInfo[tokenAddress].whitelistStartTs <= block.timestamp &&
                saleInfo[tokenAddress].whitelistEndTs > block.timestamp,
            "Only in whitelist round"
        );
        _;
    }

    modifier onlyNotWhitelist(address tokenAddress) {
        require(
            saleInfo[tokenAddress].whitelistEndTs <= block.timestamp,
            "Only in public round"
        );
        _;
    }

    function initialize(address _factory) public initializer {
        __Ownable_init();
        __UUPSUpgradeable_init();
        factory = IMemeFactory(_factory);
    }

    function createMeme(
        MemeInitializationParams calldata params
    ) external onlyFactory {
        saleInfo[params.token] = SaleInfo({
            native: IERC20(params.native),
            saleAmount: params.saleAmount,
            tokenOffset: params.tokenOffset,
            nativeOffset: params.nativeOffset,
            reserveToken: params.saleAmount + params.tokenOffset,
            reserveNative: params.nativeOffset,
            whitelistStartTs: params.whitelistStartTs,
            whitelistEndTs: params.whitelistEndTs,
            uniswapPair: params.uniswapPair,
            launching: true,
            graduated: false
        });
        if (params.initialDeposit > 0) {
            _initialBuy(params.token, params.initialDeposit, params.creator);
        }
    }

    function getSaleInfo(address token) public view returns (SaleInfo memory) {
        return saleInfo[token];
    }

    function _initialBuy(
        address tokenAddress,
        uint256 amountIn,
        address recipient
    ) internal returns (uint256) {
        IMemeToken token = IMemeToken(tokenAddress);
        SaleInfo storage sale = saleInfo[tokenAddress];
        uint256 amountToken;
        uint256 amountNative;
        (
            uint256 actualAmountIn,
            uint256 amountOut,
            uint256 nativeFee,

        ) = quoteAmountOut(tokenAddress, amountIn, true);
        (amountToken, amountNative) = (amountOut, actualAmountIn);

        require(amountToken < sale.saleAmount, "Cannot buy all");
        sale.reserveToken -= amountToken;
        sale.reserveNative += (amountNative - nativeFee);

        token.transfer(recipient, amountToken);

        _payTradingFee(tokenAddress, nativeFee, true);

        emit Buy(
            tokenAddress,
            recipient,
            amountToken,
            amountNative,
            sale.reserveToken,
            sale.reserveNative
        );
        return amountToken;
    }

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
    )
        public
        onlyLaunching(tokenAddress)
        onlyWhitelist(tokenAddress)
        returns (uint256 amountToken)
    {
        _checkWhitelistBuy(
            factory.signerAddress(),
            tokenAddress,
            id,
            tokenAllocation,
            expiredBlockNumber,
            recipient,
            signature
        );
        amountToken = _swapExactIn(
            usePermit2,
            tokenAddress,
            amountIn,
            minimumReceive,
            true,
            recipient,
            recipient,
            permit2Signature,
            permit
        );
        require(amountToken <= tokenAllocation, "Exceeds token allocation");
        emit WhitelistBuy(tokenAddress, id, amountToken);
    }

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
    )
        public
        onlyLaunching(tokenAddress)
        onlyWhitelist(tokenAddress)
        returns (uint256 amountIn)
    {
        _checkWhitelistBuy(
            factory.signerAddress(),
            tokenAddress,
            id,
            tokenAllocation,
            expiredBlockNumber,
            recipient,
            signature
        );
        require(amountOut <= tokenAllocation, "Exceeds token allocation");
        amountIn = _swapExactOut(
            usePermit2,
            tokenAddress,
            amountOut,
            maximumPay,
            true,
            recipient,
            recipient,
            permit2Signature,
            permit
        );
        emit WhitelistBuy(tokenAddress, id, amountOut);
    }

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
    )
        public
        onlyLaunching(tokenAddress)
        onlyNotWhitelist(tokenAddress)
        returns (uint256)
    {
        return
            _swapExactIn(
                usePermit2,
                tokenAddress,
                amountIn,
                minimumReceive,
                isBuyToken,
                recipient,
                onBehalfOf,
                permit2Signature,
                permit
            );
    }

    function _swapExactIn(
        bool usePermit2,
        address tokenAddress,
        uint256 amountIn,
        uint256 minimumReceive,
        bool isBuyToken,
        address recipient,
        address onBehalfOf,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) internal returns (uint256) {
        // isBuyToken: amountIn -> amountNative
        // !isBuyToken: amountIn -> amountToken

        uint256 amountToken;
        uint256 amountNative;

        IMemeToken token = IMemeToken(tokenAddress);
        SaleInfo storage sale = saleInfo[tokenAddress];

        if (isBuyToken) {
            (
                uint256 actualAmountIn,
                uint256 amountOut,
                uint256 nativeFee,

            ) = quoteAmountOut(tokenAddress, amountIn, isBuyToken);
            (amountToken, amountNative) = (amountOut, actualAmountIn);

            _pullMoney(usePermit2, address(sale.native), amountNative, permit2Signature, permit);

            require(amountToken >= minimumReceive, "Insufficient output");

            sale.reserveToken -= amountToken;
            sale.reserveNative += (amountNative - nativeFee);

            emit Buy(
                tokenAddress,
                onBehalfOf == address(0) ? recipient : onBehalfOf,
                amountToken,
                amountNative,
                sale.reserveToken,
                sale.reserveNative
            );

            _payTradingFee(tokenAddress, nativeFee, true);

            token.transfer(recipient, amountToken);

            if (sale.reserveToken == sale.tokenOffset) {
                sale.launching = false;
                emit BondingCurveEnded(tokenAddress);
            }

            return amountToken;
        } else {
            (
                uint256 actualAmountIn,
                uint256 amountOut,
                uint256 nativeFee,

            ) = quoteAmountOut(tokenAddress, amountIn, isBuyToken);
            (amountToken, amountNative) = (actualAmountIn, amountOut);

            require(amountNative >= minimumReceive, "Insufficient output");

            _pullMoney(usePermit2, tokenAddress, amountToken, permit2Signature, permit);

            sale.reserveToken += amountToken;
            sale.reserveNative -= (amountNative + nativeFee);

            _payTradingFee(tokenAddress, nativeFee, false);

            require(
                sale.native.transfer(recipient, amountNative),
                "Failed to pay native out"
            );

            emit Sell(
                tokenAddress,
                onBehalfOf == address(0) ? recipient : onBehalfOf,
                amountToken,
                amountNative,
                sale.reserveToken,
                sale.reserveNative
            );
            return amountNative;
        }
    }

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
    )
        public
        onlyLaunching(tokenAddress)
        onlyNotWhitelist(tokenAddress)
        returns (uint256)
    {
        return
            _swapExactOut(
                usePermit2,
                tokenAddress,
                amountOut,
                maximumPay,
                isBuyToken,
                recipient,
                onBehalfOf,
                permit2Signature,
                permit
            );
    }

    function _swapExactOut(
        bool usePermit2,
        address tokenAddress,
        uint256 amountOut,
        uint256 maximumPay,
        bool isBuyToken,
        address recipient,
        address onBehalfOf,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) internal returns (uint256) {
        // isBuyToken: amountOut -> amountToken
        // !isBuyToken: amountOut -> amountNative
        uint256 amountToken;
        uint256 amountNative;

        SaleInfo storage sale = saleInfo[tokenAddress];
        IMemeToken token = IMemeToken(tokenAddress);

        if (isBuyToken) {
            // native in, token out
            (
                uint256 actualAmountOut,
                uint256 amountIn,
                uint256 nativeFee
            ) = quoteAmountIn(tokenAddress, amountOut, isBuyToken);
            (amountToken, amountNative) = (actualAmountOut, amountIn);
            require(amountNative <= maximumPay, "Insuffcient input");

            _pullMoney(usePermit2, address(sale.native), amountNative, permit2Signature, permit);

            sale.reserveToken -= amountToken;
            sale.reserveNative += (amountNative - nativeFee);

            emit Buy(
                tokenAddress,
                onBehalfOf == address(0) ? recipient : onBehalfOf,
                amountToken,
                amountNative,
                sale.reserveToken,
                sale.reserveNative
            );

            _payTradingFee(tokenAddress, nativeFee, true);

            // PAYMENT
            token.transfer(recipient, amountToken);

            if (sale.reserveToken == sale.tokenOffset) {
                sale.launching = false;
                emit BondingCurveEnded(tokenAddress);
            }

            return amountNative;
        } else {
            // token in, native out
            (
                uint256 actualAmountOut,
                uint256 amountIn,
                uint256 nativeFee
            ) = quoteAmountIn(tokenAddress, amountOut, isBuyToken);
            (amountToken, amountNative) = (amountIn, actualAmountOut);
            require(amountToken <= maximumPay, "Insufficient input");

            _pullMoney(usePermit2, tokenAddress, amountToken, permit2Signature, permit);

            sale.reserveToken += amountToken;
            sale.reserveNative -= (amountNative + nativeFee);

            _payTradingFee(tokenAddress, nativeFee, false);

            require(
                sale.native.transfer(recipient, amountNative),
                "Failed to pay native out"
            );

            emit Sell(
                tokenAddress,
                onBehalfOf == address(0) ? recipient : onBehalfOf,
                amountToken,
                amountNative,
                sale.reserveToken,
                sale.reserveNative
            );

            return amountToken;
        }
    }

    function quoteAmountIn(
        address tokenAddress,
        uint256 amountOut,
        bool isBuyToken
    )
        public
        view
        onlyLaunching(tokenAddress)
        returns (uint256 actualAmountOut, uint256 amountIn, uint256 nativeFee)
    {
        actualAmountOut = amountOut;

        SaleInfo memory sale = saleInfo[tokenAddress];

        if (isBuyToken) {
            if (sale.reserveToken < amountOut + sale.tokenOffset) {
                actualAmountOut = sale.reserveToken - sale.tokenOffset;
            }
            (amountIn, nativeFee) = _ammQuoteAmountIn(
                actualAmountOut,
                sale.reserveNative,
                sale.reserveToken,
                isBuyToken
            );
        } else {
            if (sale.reserveNative < amountOut + sale.nativeOffset) {
                actualAmountOut = sale.reserveNative - sale.nativeOffset;
            }
            (amountIn, nativeFee) = _ammQuoteAmountIn(
                actualAmountOut,
                sale.reserveToken,
                sale.reserveNative,
                isBuyToken
            );
        }
    }

    function quoteAmountOut(
        address tokenAddress,
        uint256 amountIn,
        bool isBuyToken
    )
        public
        view
        onlyLaunching(tokenAddress)
        returns (
            uint256 actualAmountIn,
            uint256 amountOut,
            uint256 nativeFee,
            uint256 refund
        )
    {
        SaleInfo memory sale = saleInfo[tokenAddress];

        actualAmountIn = amountIn;

        if (isBuyToken) {
            require(
                sale.reserveToken > sale.tokenOffset,
                "Insufficient token reserve"
            );

            (amountOut, nativeFee) = _ammQuoteAmountOut(
                amountIn,
                sale.reserveNative,
                sale.reserveToken,
                isBuyToken
            );

            if (sale.reserveToken < amountOut + sale.tokenOffset) {
                amountOut = sale.reserveToken - sale.tokenOffset;
                (actualAmountIn, nativeFee) = _ammQuoteAmountIn(
                    amountOut,
                    sale.reserveNative,
                    sale.reserveToken,
                    isBuyToken
                );
                refund = amountIn - actualAmountIn;
            }
        } else {
            require(
                sale.reserveNative > sale.nativeOffset,
                "Insufficient native reserve"
            );

            (amountOut, nativeFee) = _ammQuoteAmountOut(
                amountIn,
                sale.reserveToken,
                sale.reserveNative,
                isBuyToken
            );

            if (sale.reserveNative < amountOut + sale.nativeOffset) {
                amountOut = sale.reserveNative - sale.nativeOffset;
                (actualAmountIn, nativeFee) = _ammQuoteAmountIn(
                    amountOut,
                    sale.reserveNative,
                    sale.reserveToken,
                    isBuyToken
                );
                refund = amountIn - actualAmountIn;
            }
        }
    }

    function _ammQuoteAmountIn(
        uint256 amountOut,
        uint256 reserveIn,
        uint256 reserveOut,
        bool nativeIn
    ) internal view returns (uint256, uint256) {
        if (nativeIn) {
            // native in, token out
            // (x + dX) (y - dY) = x * y
            // dX = (xy / y - dY) - x = x * dY / (y - dY)
            uint256 amountInAfterFee = FullMath.mulDivRoundingUp(
                reserveIn,
                amountOut,
                reserveOut - amountOut
            );
            uint256 amountIn = FullMath.mulDivRoundingUp(
                amountInAfterFee,
                BASIS_POINTS,
                BASIS_POINTS - factory.tradingFeeRate()
            );

            return (amountIn, amountIn - amountInAfterFee);
        } else {
            // token in, native out
            uint256 amountOutBeforeFee = FullMath.mulDivRoundingUp(
                amountOut,
                BASIS_POINTS,
                BASIS_POINTS - factory.tradingFeeRate()
            );
            uint256 nativeFee = amountOutBeforeFee - amountOut;
            uint256 amountIn = FullMath.mulDivRoundingUp(
                amountOutBeforeFee,
                reserveIn,
                reserveOut - amountOutBeforeFee
            );
            return (amountIn, nativeFee);
        }
    }

    function _ammQuoteAmountOut(
        uint256 amountIn,
        uint256 reserveIn,
        uint256 reserveOut,
        bool isNativeIn
    ) internal view returns (uint256, uint256) {
        if (isNativeIn) {
            // native in, token out
            uint256 nativeFee = FullMath.mulDivRoundingUp(
                amountIn,
                factory.tradingFeeRate(),
                BASIS_POINTS
            );
            uint256 amountInAfterFee = amountIn - nativeFee;

            return (
                FullMath.mulDiv(
                    amountInAfterFee,
                    reserveOut,
                    reserveIn + amountInAfterFee
                ),
                nativeFee
            );
        } else {
            // token in, native out
            uint256 amountOutBeforeFee = FullMath.mulDiv(
                amountIn,
                reserveOut,
                reserveIn + amountIn
            );
            uint256 nativeFee = FullMath.mulDivRoundingUp(
                amountOutBeforeFee,
                factory.tradingFeeRate(),
                BASIS_POINTS
            );
            return (amountOutBeforeFee - nativeFee, nativeFee);
        }
    }

    function injectLiquidity(
        address tokenAddress
    ) external onlyNotLaunching(tokenAddress) {
        require(msg.sender == factory.migratorAddress(), "Only migrator");

        SaleInfo storage sale = saleInfo[tokenAddress];

        require(!sale.graduated, "Token already graduated");

        IMemeToken token = IMemeToken(tokenAddress);
        token.setEndLaunching();
        sale.graduated = true;

        uint256 nativeRaised = sale.reserveNative - sale.nativeOffset;
        uint256 earnedListingFee = FullMath.mulDivRoundingUp(
            nativeRaised,
            factory.listingFeeRate(),
            BASIS_POINTS
        );
        uint256 nativeLiquidity = nativeRaised - earnedListingFee;
        uint256 tokenLiquidity = token.totalSupply() - sale.saleAmount;

        require(
            token.transfer(sale.uniswapPair, tokenLiquidity), // mint liquidity amount to the pair
            "Failed to deposit token into the pair"
        );
        require(
            sale.native.transfer(sale.uniswapPair, nativeLiquidity),
            "Failed to deposit native into the pair"
        ); // transfer native to the pair
        IPool(sale.uniswapPair).mint(address(0xdead)); // call low level mint function on pair

        _payListingFee(tokenAddress, earnedListingFee);
        emit List(
            tokenAddress,
            tokenLiquidity,
            nativeLiquidity,
            sale.uniswapPair
        );
    }

    function _payTradingFee(
        address tokenAddress,
        uint256 totalFee,
        bool isBuy
    ) internal {
        SaleInfo memory sale = saleInfo[tokenAddress];
        require(
            sale.native.transfer(factory.treasury(), totalFee),
            "Failed to pay trading fee to treasury"
        );

        emit TradingFeeCollected(
            tokenAddress,
            address(sale.native),
            factory.treasury(),
            totalFee,
            sale.reserveToken,
            sale.reserveNative,
            isBuy
        );
    }

    function _payListingFee(address tokenAddress, uint256 totalFee) internal {
        SaleInfo memory sale = saleInfo[tokenAddress];

        require(
            sale.native.transfer(factory.treasury(), totalFee),
            "Failed to pay trading fee to treasury"
        );

        emit ListingFeeCollected(
            tokenAddress,
            address(sale.native),
            factory.treasury(),
            totalFee
        );
    }

    function _pullMoney(
        bool usePermit2,
        address token,
        uint256 amount,
        bytes memory permit2Signature,
        ISignatureTransfer.PermitTransferFrom memory permit
    ) internal {
        if(!usePermit2) {
            require(
                IERC20(token).transferFrom(msg.sender, address(this), amount),
                "Failed to pull money"
            );
            return;
        }
        require(
            permit.permitted.token == token,
            "Wrong permit2 token"
        );
        ISignatureTransfer.SignatureTransferDetails
            memory transferDetails = ISignatureTransfer
                .SignatureTransferDetails({
                    to: address(this),
                    requestedAmount: amount
                });
        PERMIT2.permitTransferFrom(
            permit,
            transferDetails,
            msg.sender,
            permit2Signature
        );
    }

    function _authorizeUpgrade(
        address newImplementation
    ) internal override onlyOwner {}
}
