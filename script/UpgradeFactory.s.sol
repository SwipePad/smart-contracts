// // SPDX-License-Identifier: UNLICENSED
// pragma solidity ^0.8.0;

// import "forge-std/Script.sol";
// import "../src/MemeFactory.sol";
// import "../src/Meme.sol";

// import "../src/interfaces/ISingletonFactory.sol";

// contract UpgradeMeme is Script {
//     function run() external {
//         vm.startBroadcast();
        
//         UUPSUpgradeable factory = UUPSUpgradeable(
//             0xe7CAa1DA42B14376F016f31Fb54f09EAc86F5177
//         );

//         MemeFactory newFactory = new MemeFactory();
//         factory.upgradeTo(address(newFactory));
//         vm.stopBroadcast();
//     }

//     function run1() external {
//         vm.startBroadcast();

//         // Deployment parameters
//         uint256 totalSupply = 1e9 ether;
//         uint256 saleAmount = 8e8 ether;
//         uint256 tokenOffset = 266666666.667 ether;

//         IERC20 wld = IERC20(0x2cFc85d8E48F8EAB294be644d9E25C3030863003);
//         IERC20 mockWld = IERC20(0x8603a12c549007a3AFE026EFAD797640Bda30760);
//         // IERC20 eth = IERC20(0x4200000000000000000000000000000000000006);

//         MemeFactory factory = MemeFactory(0xe7CAa1DA42B14376F016f31Fb54f09EAc86F5177);

//         IMemeFactory.BondingCurveConfig memory wldConfig = IMemeFactory
//             .BondingCurveConfig({
//                 creationFee: 20 ether,
//                 tokenOffset: tokenOffset,
//                 nativeOffset: 350 ether,
//                 totalSupply: totalSupply,
//                 saleAmount: saleAmount
//             });

//         factory.setCurveConfiguration(address(wld), wldConfig);
//         factory.setCurveConfiguration(address(mockWld), wldConfig);
//         vm.stopBroadcast();
//     }
// }
