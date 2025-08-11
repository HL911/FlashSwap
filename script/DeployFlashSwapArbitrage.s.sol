// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Script.sol";
import "../src/FlashSwapArbitrage.sol";

contract DeployFlashSwapArbitrage is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // 从环境变量或硬编码获取已部署的合约地址
        // 这些地址来自之前的部署
        address routerA = 0x2120E056df6b184a82364729E970F2824CdD8c8a;
        address routerB = 0xc6932BB987d8c854689ee3dBCCAB86CCE1EE38F2;
        address factoryA = 0x76774F35f77167476Def04691C1a5de33Bb380f8;
        address factoryB = 0x59c6b90fAc3583Ef6d6EE5e184D575effdf34De1;

        // 部署闪电贷套利合约
        FlashSwapArbitrage arbitrage = new FlashSwapArbitrage(
            routerA,
            routerB,
            factoryA,
            factoryB
        );

        console.log("FlashSwapArbitrage deployed at:", address(arbitrage));
        console.log("Router A:", routerA);
        console.log("Router B:", routerB);
        console.log("Factory A:", factoryA);
        console.log("Factory B:", factoryB);

        vm.stopBroadcast();
    }
}