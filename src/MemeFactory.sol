// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {Create2} from "@openzeppelin/contracts/utils/Create2.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {IMemeFactory} from "./interfaces/IMemeFactory.sol";
import {IPoolFactory} from "./interfaces/IPoolFactory.sol";
import {IPool} from "./interfaces/IPool.sol";
import {IMeme} from "./interfaces/IMeme.sol";
import {IERC20} from "@openzeppelin/contracts/interfaces/IERC20.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "./MemeToken.sol";
import {ISignatureTransfer} from "./interfaces/ISignatureTransfer.sol";
import "forge-std/console.sol";

contract MemeFactory is IMemeFactory, UUPSUpgradeable, OwnableUpgradeable {
    event FeeConfigurationSet(
        address treasury,
        uint256 tradingFeeRate,
        uint256 listingFeeRate
    );

    event CurveSet(
        address native,
        uint256 creationFee,
        uint256 totalSupply,
        uint256 saleAmount,
        uint256 tokenOffset,
        uint256 nativeOffset
    );

    event ConfigurationSet(
        address migratorAddress,
        address signerAddress,
        address uniswapV2Factory
    );
    event MemeCreated(
        address token,
        address creator,
        address native,
        uint256 totalSupply,
        uint256 saleAmount,
        uint256 tokenOffset,
        uint256 nativeOffset,
        uint256 tokenId
    );
    event CreationFeeCollected(
        address token,
        address native,
        address treasury,
        uint256 creationFee
    );

    IMeme public meme;

    IPoolFactory public DEX_FACTORY;

    address public signerAddress;
    address public migratorAddress;

    // Fee config

    // hold treasury
    address public treasury;

    uint256 public tradingFeeRate;

    uint256 public listingFeeRate;

    mapping(address => BondingCurveConfig) public bondingCurveConfig;

    mapping(address => bool) public whitelistedCreators;

    ISignatureTransfer public constant PERMIT2 =
        ISignatureTransfer(0x000000000022D473030F116dDEE9F6B43aC78BA3);

    function initialize(
        InitializationParams calldata params
    ) public initializer {
        __Ownable_init();
        __UUPSUpgradeable_init();

        meme = IMeme(params.meme);

        DEX_FACTORY = IPoolFactory(params.uniswapV2Factory);

        migratorAddress = params.migratorAddress;
        signerAddress = params.signerAddress;

        treasury = params.treasury;

        tradingFeeRate = params.tradingFeeRate;
        listingFeeRate = params.listingFeeRate;
    }

    function setWhitelistedCreator(
        address creator,
        bool whitelisted
    ) external onlyOwner {
        whitelistedCreators[creator] = whitelisted;
    }

    function setUniV2Factory(address _uniV2Factory) external onlyOwner {
        DEX_FACTORY = IPoolFactory(_uniV2Factory);
        _emitConfigurationSet();
    }

    function setSignerAddress(address _signer) external onlyOwner {
        signerAddress = _signer;
        _emitConfigurationSet();
    }

    function setMigratorAddress(address _migrator) external onlyOwner {
        migratorAddress = _migrator;
        _emitConfigurationSet();
    }

    function setTreasury(address _treasury) external onlyOwner {
        treasury = _treasury;
        _emitFeeConfigurationSet();
    }

    function setTradingFeeRate(uint256 _tradingFeeRate) external onlyOwner {
        tradingFeeRate = _tradingFeeRate;
        _emitFeeConfigurationSet();
    }

    function setListingFeeRate(uint256 _listingFeeRate) external onlyOwner {
        listingFeeRate = _listingFeeRate;
        _emitFeeConfigurationSet();
    }

    function setCurveConfiguration(
        address native,
        BondingCurveConfig calldata config
    ) external onlyOwner {
        bondingCurveConfig[native] = config;
        emit CurveSet(
            native,
            config.creationFee,
            config.totalSupply,
            config.saleAmount,
            config.tokenOffset,
            config.nativeOffset
        );
    }

    function createMeme(
        MemeCreationParams calldata params
    ) external returns (address token) {
        require(
            params.whitelistEndTs >= params.whitelistStartTs,
            "invalid whitelist times"
        );

        BondingCurveConfig memory config = bondingCurveConfig[params.native];

        require(config.totalSupply > 0, "Native is not supported");

        bytes32 salt = keccak256(abi.encodePacked(params.tokenId));

        token = Create2.deploy(
            0,
            salt,
            abi.encodePacked(type(MemeToken).creationCode)
        );

        address uniswapPair = DEX_FACTORY.getPool(token, params.native, false);

        if (uniswapPair == address(0)) {
            uniswapPair = DEX_FACTORY.createPool(token, params.native, false);
        }

        MemeToken(token).initialize(
            params.name,
            params.symbol,
            address(meme),
            uniswapPair,
            config.totalSupply
        );

        bool exemptFee = false;
        if (whitelistedCreators[msg.sender]) {
            exemptFee = true;
        } else if (params.signature.length > 0) {
            require(params.expiredBlockNumber > block.number, "Expired");
            bytes32 hashedPayload = keccak256(
                abi.encodePacked(
                    params.tokenId,
                    msg.sender,
                    params.expiredBlockNumber
                )
            );
            _validateFeeFreeSig(hashedPayload, params.signature);
            exemptFee = true;
        }

        uint256 requiredNative = params.initialDeposit +
            (exemptFee ? 0 : config.creationFee);
        
        if (requiredNative > 0) {
            if (params.usePermit2) {
                require(
                    params.permit.permitted.token == params.native,
                    "Wrong permit2 token"
                );
                ISignatureTransfer.SignatureTransferDetails
                    memory transferDetails = ISignatureTransfer
                        .SignatureTransferDetails({
                            to: address(this),
                            requestedAmount: requiredNative
                        });
                PERMIT2.permitTransferFrom(
                    params.permit,
                    transferDetails,
                    msg.sender,
                    params.permit2Signature
                );
            } else {
                require(
                    IERC20(params.native).transferFrom(msg.sender, address(this), requiredNative),
                    "Failed to pull native token"
                );
            }
        }

        if (params.initialDeposit > 0) {
            IERC20(params.native).transfer(address(meme), params.initialDeposit);
        }

        meme.createMeme(
            IMeme.MemeInitializationParams({
                token: token,
                native: params.native,
                creator: params.creator,
                initialDeposit: params.initialDeposit,
                saleAmount: config.saleAmount,
                tokenOffset: config.tokenOffset,
                nativeOffset: config.nativeOffset,
                whitelistStartTs: params.whitelistStartTs,
                whitelistEndTs: params.whitelistEndTs,
                uniswapPair: uniswapPair
            })
        );

        emit MemeCreated(
            token,
            params.creator,
            params.native,
            config.totalSupply,
            config.saleAmount,
            config.tokenOffset,
            config.nativeOffset,
            params.tokenId
        );

        if (!exemptFee) {
            _payCreationFee(token, params.native, config.creationFee);
        }
    }

    function getMemeAddress(uint256 _tokenId) public view returns (address) {
        bytes32 salt = keccak256(abi.encodePacked(_tokenId));

        return
            Create2.computeAddress(
                salt,
                keccak256(abi.encodePacked(type(MemeToken).creationCode))
            );
    }

    function _emitFeeConfigurationSet() private {
        emit FeeConfigurationSet(treasury, tradingFeeRate, listingFeeRate);
    }
    function _emitConfigurationSet() private {
        emit ConfigurationSet(
            migratorAddress,
            signerAddress,
            address(DEX_FACTORY)
        );
    }

    function _payCreationFee(
        address token,
        address native,
        uint256 totalFee
    ) private {
        require(
            IERC20(native).transfer(treasury, totalFee),
            "Failed to pay creation fee to treasury"
        );

        emit CreationFeeCollected(token, native, treasury, totalFee);
    }

    function _validateFeeFreeSig(
        bytes32 hashedPayload,
        bytes memory signature
    ) internal view {
        address signer = ECDSA.recover(
            ECDSA.toEthSignedMessageHash(hashedPayload),
            signature
        );

        require(
            whitelistedCreators[signer],
            "Signer is not whitelisted or invalid signature"
        );
    }

    function _authorizeUpgrade(
        address newImplementation
    ) internal override onlyOwner {}
}
