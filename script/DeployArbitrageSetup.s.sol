// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Script.sol";
import {UniswapV2Factory} from "../src/uniswap-v2-core/UniswapV2Factory.sol";
import {UniswapV2Router02} from "../src/uniswap-v2-periphery/UniswapV2Router02.sol";
import {WETH9} from "../src/WETH.sol";
import {MyErc20} from "../src/MyErc20.sol";

contract DeployArbitrageSetup is Script {
    struct DeploymentAddresses {
        address weth;
        address tokenA;
        address tokenB;
        address factoryA;
        address routerA;
        address factoryB;
        address routerB;
        address pairA;
        address pairB;
    }
    
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        console.log("Deployer address:", deployer);
        console.log("Deployer balance:", deployer.balance);
        
        vm.startBroadcast(deployerPrivateKey);
        
        DeploymentAddresses memory addresses = deployContracts(deployer);
        setupLiquidity(addresses, deployer);
        
        vm.stopBroadcast();
        
        logDeploymentInfo(addresses);
    }
    
    function deployContracts(address deployer) internal returns (DeploymentAddresses memory addresses) {
        // 1. 部署 WETH 合约
        WETH9 weth = new WETH9();
        addresses.weth = address(weth);
        console.log("WETH deployed at:", addresses.weth);
        
        // 2. 部署两个MyToken ERC20合约
        addresses.tokenA = address(new MyErc20("Token A", "TKA"));
        addresses.tokenB = address(new MyErc20("Token B", "TKB"));
        console.log("TokenA deployed at:", addresses.tokenA);
        console.log("TokenB deployed at:", addresses.tokenB);
        
        // 3. 部署第一套Uniswap V2系统 (PoolA)
        addresses.factoryA = address(new UniswapV2Factory(deployer));
        addresses.routerA = address(new UniswapV2Router02(addresses.factoryA, addresses.weth));
        console.log("FactoryA deployed at:", addresses.factoryA);
        console.log("RouterA deployed at:", addresses.routerA);
        
        // 4. 部署第二套Uniswap V2系统 (PoolB)
        addresses.factoryB = address(new UniswapV2Factory(deployer));
        addresses.routerB = address(new UniswapV2Router02(addresses.factoryB, addresses.weth));
        console.log("FactoryB deployed at:", addresses.factoryB);
        console.log("RouterB deployed at:", addresses.routerB);
    }
    
    function setupLiquidity(DeploymentAddresses memory addresses, address deployer) internal {
        MyErc20 tokenA = MyErc20(addresses.tokenA);
        MyErc20 tokenB = MyErc20(addresses.tokenB);
        UniswapV2Router02 routerA = UniswapV2Router02(payable(addresses.routerA));
        UniswapV2Router02 routerB = UniswapV2Router02(payable(addresses.routerB));
        UniswapV2Factory factoryA = UniswapV2Factory(addresses.factoryA);
        UniswapV2Factory factoryB = UniswapV2Factory(addresses.factoryB);
        
        // 为路由器授权代币
        uint256 maxApproval = type(uint256).max;
        tokenA.approve(addresses.routerA, maxApproval);
        tokenB.approve(addresses.routerA, maxApproval);
        tokenA.approve(addresses.routerB, maxApproval);
        tokenB.approve(addresses.routerB, maxApproval);
        
        // 创建PoolA流动池 (TokenA/TokenB) - 价格比例 1:2
        routerA.addLiquidity(
            addresses.tokenA,
            addresses.tokenB,
            100 * 10**18,
            200 * 10**18,
            0,
            0,
            deployer,
            block.timestamp + 300
        );
        
        addresses.pairA = factoryA.getPair(addresses.tokenA, addresses.tokenB);
        console.log("PoolA created at:", addresses.pairA);
        
        // 创建PoolB流动池 (TokenA/TokenB) - 价格比例 1:1.5
        routerB.addLiquidity(
            addresses.tokenA,
            addresses.tokenB,
            100 * 10**18,
            150 * 10**18,
            0,
            0,
            deployer,
            block.timestamp + 300
        );
        
        addresses.pairB = factoryB.getPair(addresses.tokenA, addresses.tokenB);
        console.log("PoolB created at:", addresses.pairB);
    }
    
    function logDeploymentInfo(DeploymentAddresses memory addresses) internal view {
        console.log("\n=== Arbitrage Environment Deployed ===");
        console.log("WETH:", addresses.weth);
        console.log("TokenA:", addresses.tokenA);
        console.log("TokenB:", addresses.tokenB);
        console.log("");
        console.log("=== PoolA (Price: 1 TokenA = 2 TokenB) ===");
        console.log("FactoryA:", addresses.factoryA);
        console.log("RouterA:", addresses.routerA);
        console.log("PairA:", addresses.pairA);
        console.log("");
        console.log("=== PoolB (Price: 1 TokenA = 1.5 TokenB) ===");
        console.log("FactoryB:", addresses.factoryB);
        console.log("RouterB:", addresses.routerB);
        console.log("PairB:", addresses.pairB);
        console.log("");
        console.log("=== Arbitrage Opportunity ===");
        console.log("Buy TokenA in PoolB, Sell in PoolA");
        console.log("Expected profit: 0.5 TokenB per TokenA");
    }
}