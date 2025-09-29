// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "forge-std/Script.sol";
import "../src/MemeFactory.sol";
import "../src/Meme.sol";
import "../src/MemeToken.sol";
import "../src/NativeWrapper.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import "../src/interfaces/ISingletonFactory.sol";

contract DeployMemeFactory is Script {
    function run() external {
        vm.startBroadcast();

        // Deployment parameters
        uint256 totalSupply = 1e9 ether;
        uint256 saleAmount = 8e8 ether;
        uint256 tokenOffset = 266666666.667 ether;

        address uniV2Factory = 0x4EaA644d57dF68f48447054dEA29b7EFa7211356;
        address treasury = 0xc04750A906bf931e458c042A85A3D828b8A519B0;

        IERC20 wld = IERC20(0x2cFc85d8E48F8EAB294be644d9E25C3030863003);
        IERC20 mockWld = IERC20(0x8603a12c549007a3AFE026EFAD797640Bda30760);
        IERC20 eth = IERC20(0x4200000000000000000000000000000000000006);

        Meme memeImplementation = new Meme();
        MemeFactory factoryImplementation = new MemeFactory();

        ERC1967Proxy memeProxy = new ERC1967Proxy(
            address(memeImplementation),
            ""
        );

        Meme meme = Meme(address(memeProxy));
        ERC1967Proxy proxy = new ERC1967Proxy(
            address(factoryImplementation),
            ""
        );
        MemeFactory factory = MemeFactory(address(proxy));

        IMemeFactory.InitializationParams memory params = IMemeFactory
            .InitializationParams({
                meme: address(meme),
                uniswapV2Factory: uniV2Factory,
                migratorAddress: 0xa76dDf8e5411264cB28173E2dc45d35B6e380Cc2,
                signerAddress: 0xAa46ddbBe52204eDeE64453BaB0855002Cb05236,
                treasury: treasury,
                tradingFeeRate: 100,
                listingFeeRate: 500
            });
        factory.initialize(params);
        meme.initialize(address(factory));

        console.log("Factory address: %s", address(factory));
        console.log("Meme address: %s", address(meme));
        console.log("Factory owner: %s", factory.owner());

        IMemeFactory.BondingCurveConfig memory wldConfig = IMemeFactory
            .BondingCurveConfig({
                creationFee: 20 ether,
                tokenOffset: tokenOffset,
                nativeOffset: 350 ether,
                totalSupply: totalSupply,
                saleAmount: saleAmount
            });

        factory.setCurveConfiguration(address(wld), wldConfig);
        factory.setCurveConfiguration(address(mockWld), wldConfig);

        NativeWrapper wrapperImplementation = new NativeWrapper();
        ERC1967Proxy wrapperProxy = new ERC1967Proxy(
            address(wrapperImplementation),
            ""
        );
        NativeWrapper wrapper = NativeWrapper(payable(address(wrapperProxy)));
        wrapper.initialize(address(eth), address(factory), address(meme));
        console.log("Wrapper address: %s", address(wrapper));
        vm.stopBroadcast();
    }
}
