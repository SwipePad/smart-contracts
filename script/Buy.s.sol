// // SPDX-License-Identifier: UNLICENSED
// pragma solidity ^0.8.0;
// import "../src/NativeWrapper.sol";
// import {IERC20} from "@openzeppelin/contracts/interfaces/IERC20.sol";

// import "forge-std/Script.sol";

// contract BuyMeme is Script {

//     function run1() external {
//         vm.startBroadcast();
//         address token = address(0xC16bdb158FF559376695e04BD6Fa38B696Be79BF);
//         // Deployment parameters
//         uint256 amountIn = 1200 ether;
//         NativeWrapper wrapper = NativeWrapper(
//             payable(0xAf24D87A919a27A15D88ecBAd3B2F9cf39e4fA4a)
//         );
//         wrapper.swapExactIn{value: amountIn}(
//             token,
//             amountIn,
//             0,
//             true,
//             0x5987aAf6B3828a7E54530059c320aE8b0ef8eDd2
//         );
//         vm.stopBroadcast();
//     }

//     function run() external {
//         vm.startBroadcast();
//         IERC20 token = IERC20(0x8603a12c549007a3AFE026EFAD797640Bda30760);

//         token.transfer(address(0xdCa5CB515dE3E710D76C82310E7e15ad091890f8), 100000 ether);
//         vm.stopBroadcast();
//     }
// }
