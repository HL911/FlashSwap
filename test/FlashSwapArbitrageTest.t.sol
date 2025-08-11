// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Test.sol";
import "../src/FlashSwapArbitrage.sol";

interface IERC20Token {
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
}

contract FlashSwapArbitrageTest is Test {
    FlashSwapArbitrage arbitrage;
    
    // 使用已部署在Sepolia的合约地址
    address constant TOKEN_A = 0xb6e00885FF51992eF0D05356828c3e29E1e95Ee7;
    address constant TOKEN_B = 0x9C301a7832aA97989D7a19D31Bc71E9f7e31fc33;
    address constant ARBITRAGE_CONTRACT = 0x5151c11E6B9a8ACF60d3b80fcA1C38a370DE7FAb;
    address constant FACTORY_A = 0x76774F35f77167476Def04691C1a5de33Bb380f8;
    address constant FACTORY_B = 0x59c6b90fAc3583Ef6d6EE5e184D575effdf34De1;
    
    IERC20Token tokenA;
    IERC20Token tokenB;
    
    string constant SEPOLIA_RPC = "https://sepolia.infura.io/v3/3dbfb8be9fbd4be19fec5cae43e6a8a7";

    function setUp() public {
        // Fork Sepolia 测试网
        vm.createFork(SEPOLIA_RPC);
        vm.selectFork(0);
        
        // 连接到已部署的合约
        arbitrage = FlashSwapArbitrage(ARBITRAGE_CONTRACT);
        tokenA = IERC20Token(TOKEN_A);
        tokenB = IERC20Token(TOKEN_B);
    }

    function testSetup() public {
        // 测试基本设置
        assertTrue(address(arbitrage) != address(0));
        assertTrue(address(tokenA) != address(0));
        assertTrue(address(tokenB) != address(0));
        
        console.log("Arbitrage Contract:", address(arbitrage));
        console.log("Token A:", address(tokenA));
        console.log("Token B:", address(tokenB));
    }

    function testGetPrices() public {
        (uint256 priceA, uint256 priceB) = arbitrage.getPrices(TOKEN_A, TOKEN_B);
        
        console.log("Price in Pool A:", priceA);
        console.log("Price in Pool B:", priceB);
        
        // 记录价格信息
        assertTrue(priceA > 0 || priceB > 0);
    }

    function testIsProfitable() public {
        uint256 testAmount = 1e18; // 1 TokenA
        bool profitable = arbitrage.isProfitable(TOKEN_A, TOKEN_B, testAmount);
        
        console.log("Is profitable for 1 TokenA:", profitable);
        console.log("Test amount:", testAmount);
    }

    function testCalculateProfit() public {
        uint256 testAmount = 1e18; // 1 TokenA
        
        // 首先检查是否有套利机会
        bool profitable = arbitrage.isProfitable(TOKEN_A, TOKEN_B, testAmount);
        console.log("Is profitable:", profitable);
        
        if (profitable) {
            uint256 profit = arbitrage.calculateProfit(TOKEN_A, TOKEN_B, testAmount);
            console.log("Expected profit for 1 TokenA:", profit);
            assertTrue(profit > 0);
        } else {
            console.log("No arbitrage opportunity found");
        }
    }

    function testContractBalances() public {
        // 检查合约余额
        uint256 balanceA = tokenA.balanceOf(ARBITRAGE_CONTRACT);
        uint256 balanceB = tokenB.balanceOf(ARBITRAGE_CONTRACT);
        
        console.log("Contract TokenA balance:", balanceA);
        console.log("Contract TokenB balance:", balanceB);
    }

    function testArbitrageWithDifferentAmounts() public {
        uint256[] memory amounts = new uint256[](3);
        amounts[0] = 0.1e18;  // 0.1 TokenA
        amounts[1] = 1e18;    // 1 TokenA
        amounts[2] = 5e18;    // 5 TokenA
        
        for (uint i = 0; i < amounts.length; i++) {
            uint256 amount = amounts[i];
            bool profitable = arbitrage.isProfitable(TOKEN_A, TOKEN_B, amount);
            
            console.log("Amount:", amount);
            console.log("Profitable:", profitable);
            
            if (profitable) {
                uint256 profit = arbitrage.calculateProfit(TOKEN_A, TOKEN_B, amount);
                console.log("Profit:", profit);
            }
            console.log("---");
        }
    }

    function testFullArbitrageFlow() public {
        console.log("=== Full Arbitrage Flow Test ===");
        
        // 1. 检查价格
        (uint256 priceA, uint256 priceB) = arbitrage.getPrices(TOKEN_A, TOKEN_B);
        console.log("Price in Pool A:", priceA);
        console.log("Price in Pool B:", priceB);
        
        // 计算价格差异百分比
        uint256 priceDiff = priceA > priceB ? priceA - priceB : priceB - priceA;
        uint256 higherPrice = priceA > priceB ? priceA : priceB;
        uint256 diffPercentage = (priceDiff * 10000) / higherPrice; // 基点 (1% = 100基点)
        console.log("Price difference (basis points):", diffPercentage);
        
        // 2. 检查套利机会
        uint256 testAmount = 1e18;
        bool profitable = arbitrage.isProfitable(TOKEN_A, TOKEN_B, testAmount);
        console.log("Is profitable:", profitable);
        
        // 3. 详细分析套利计算
        console.log("=== Detailed Arbitrage Analysis ===");
        this.analyzeArbitrage(testAmount);
        
        // 4. 如果有套利机会，计算预期利润
        if (profitable) {
            uint256 expectedProfit = arbitrage.calculateProfit(TOKEN_A, TOKEN_B, testAmount);
            console.log("Expected profit:", expectedProfit);
            
            // 检查合约余额
            uint256 initialBalanceA = tokenA.balanceOf(ARBITRAGE_CONTRACT);
            uint256 initialBalanceB = tokenB.balanceOf(ARBITRAGE_CONTRACT);
            console.log("Initial balance A:", initialBalanceA);
            console.log("Initial balance B:", initialBalanceB);
            
            console.log("Arbitrage opportunity found! Ready for execution.");
        } else {
             console.log("No arbitrage opportunity found at current prices.");
             console.log("=== Trying Reverse Direction ===");
             this.analyzeReverseArbitrage(testAmount);
         }
     }
     
     function testContractBasics() public {
         console.log("=== Testing Contract Basics ===");
         
         // 检查合约是否存在
         uint256 codeSize;
         assembly {
             codeSize := extcodesize(ARBITRAGE_CONTRACT)
         }
         console.log("Contract code size:", codeSize);
         assertTrue(codeSize > 0, "Contract should have code");
         
         // 检查工厂地址
         try arbitrage.factoryA() returns (IUniswapV2Factory factory) {
             console.log("FactoryA address:", address(factory));
         } catch {
             console.log("Failed to get factoryA");
         }
         
         try arbitrage.factoryB() returns (IUniswapV2Factory factory) {
             console.log("FactoryB address:", address(factory));
         } catch {
             console.log("Failed to get factoryB");
         }
         
         // 检查路由器地址
         try arbitrage.routerA() returns (address router) {
             console.log("RouterA address:", router);
         } catch {
             console.log("Failed to get routerA");
         }
         
         try arbitrage.routerB() returns (address router) {
             console.log("RouterB address:", router);
         } catch {
             console.log("Failed to get routerB");
         }
         
         // 测试isProfitableDirection函数是否存在
         console.log("=== Testing Function Existence ===");
         try arbitrage.isProfitableDirection(TOKEN_A, TOKEN_B, 1 ether, true) returns (bool result) {
             console.log("isProfitableDirection (forward) exists, result:", result);
         } catch {
             console.log("isProfitableDirection function does not exist or failed");
         }
         
         try arbitrage.isProfitableDirection(TOKEN_A, TOKEN_B, 1 ether, false) returns (bool result) {
             console.log("isProfitableDirection (reverse) exists, result:", result);
         } catch {
             console.log("isProfitableDirection (reverse) function does not exist or failed");
         }
         
         // 测试其他可用函数
         try arbitrage.isProfitable(TOKEN_A, TOKEN_B, 1 ether) returns (bool result) {
             console.log("isProfitable function exists, result:", result);
         } catch {
             console.log("isProfitable function failed");
         }
         
         try arbitrage.calculateProfit(TOKEN_A, TOKEN_B, 1 ether) returns (uint256 profit) {
             console.log("calculateProfit function exists, result:", profit);
         } catch {
             console.log("calculateProfit function failed");
         }
         
         try arbitrage.getPrices(TOKEN_A, TOKEN_B) returns (uint256 priceA, uint256 priceB) {
             console.log("getPrices function exists, priceA:", priceA, "priceB:", priceB);
         } catch {
             console.log("getPrices function failed");
         }
     }
     
     function testReserveMapping() public {
         console.log("=== Testing Reserve Mapping ===");
         
         address pairA = IUniswapV2Factory(arbitrage.factoryA()).getPair(TOKEN_A, TOKEN_B);
         address pairB = IUniswapV2Factory(arbitrage.factoryB()).getPair(TOKEN_A, TOKEN_B);
         
         (uint112 reserve0A, uint112 reserve1A,) = IUniswapV2Pair(pairA).getReserves();
         address token0A = IUniswapV2Pair(pairA).token0();
         
         console.log("Pool A - reserve0:", uint256(reserve0A));
         console.log("Pool A - reserve1:", uint256(reserve1A));
         console.log("Pool A - token0:", token0A);
         console.log("TokenA:", TOKEN_A);
         console.log("TokenB:", TOKEN_B);
         
         bool isTokenBToken0A = TOKEN_B == token0A;
         console.log("Is TokenB token0 in Pool A:", isTokenBToken0A);
         
         uint256 reserveTokenBInA = isTokenBToken0A ? uint256(reserve0A) : uint256(reserve1A);
         uint256 reserveTokenAInA = isTokenBToken0A ? uint256(reserve1A) : uint256(reserve0A);
         
         console.log("Pool A - TokenB reserve:", reserveTokenBInA);
         console.log("Pool A - TokenA reserve:", reserveTokenAInA);
         
         // 获取Pool B信息
         (uint112 reserve0B, uint112 reserve1B,) = IUniswapV2Pair(pairB).getReserves();
         address token0B = IUniswapV2Pair(pairB).token0();
         
         bool isTokenBToken0InB = TOKEN_B == token0B;
         uint256 reserveTokenBInB = isTokenBToken0InB ? uint256(reserve0B) : uint256(reserve1B);
         uint256 reserveTokenAInB = isTokenBToken0InB ? uint256(reserve1B) : uint256(reserve0B);
         
         console.log("Pool B - TokenB reserve:", reserveTokenBInB);
         console.log("Pool B - TokenA reserve:", reserveTokenAInB);
         
         // 检查流动性
         uint256 testAmount = 1 ether;
         console.log("Amount to arbitrage:", testAmount);
         console.log("Pool A TokenA reserve >= amount?", reserveTokenAInA >= testAmount);
         console.log("Pool B TokenA reserve >= amount?", reserveTokenAInB >= testAmount);
         console.log("Amount >= Pool A TokenA reserve?", testAmount >= reserveTokenAInA);
         console.log("Amount >= Pool B TokenA reserve?", testAmount >= reserveTokenAInB);
         
         // 手动计算amountOut
         uint256 amountOut = (reserveTokenBInA * testAmount * 997) / 
             ((reserveTokenAInA * 1000) + (testAmount * 997));
         
         console.log("Manual calculation - amountOut:", amountOut);
         
         // 手动计算amountToRepay
         uint256 amountToRepay = (reserveTokenBInB * testAmount * 1000) / 
             ((reserveTokenAInB - testAmount) * 997) + 1;
         
         console.log("Manual calculation - amountToRepay:", amountToRepay);
         console.log("Is profitable?", amountOut > amountToRepay);
     }
     
     function testIsProfitableDebug() public {
        console.log("=== Debug isProfitable function ===");
        
        // 首先检查基本信息
          address factoryAAddr = address(arbitrage.factoryA());
          address factoryBAddr = address(arbitrage.factoryB());
          address pairA = IUniswapV2Factory(factoryAAddr).getPair(TOKEN_A, TOKEN_B);
          address pairB = IUniswapV2Factory(factoryBAddr).getPair(TOKEN_A, TOKEN_B);
          console.log("PairA address:", pairA);
          console.log("PairB address:", pairB);
         
         // 检查reserves
         (uint112 reserveA0, uint112 reserveA1,) = IUniswapV2Pair(pairA).getReserves();
         (uint112 reserveB0, uint112 reserveB1,) = IUniswapV2Pair(pairB).getReserves();
         console.log("PairA reserves:", uint256(reserveA0), uint256(reserveA1));
         console.log("PairB reserves:", uint256(reserveB0), uint256(reserveB1));
         
         // 检查token0
         address token0A = IUniswapV2Pair(pairA).token0();
         address token0B = IUniswapV2Pair(pairB).token0();
         console.log("PairA token0:", token0A);
         console.log("PairB token0:", token0B);
         console.log("TokenA address:", TOKEN_A);
          console.log("TokenB address:", TOKEN_B);
          
          // 测试一个更大的数量
           uint256 testAmount = 1 ether;
           console.log("Testing with amount:", testAmount);
          
          // 测试isProfitable
           bool contractResult = arbitrage.isProfitable(TOKEN_A, TOKEN_B, testAmount);
           console.log("Contract isProfitable result:", contractResult);
           
           // 测试两个方向
           try arbitrage.isProfitableDirection(TOKEN_A, TOKEN_B, testAmount, true) returns (bool forwardResult) {
                console.log("Forward direction (A->B) profitable:", forwardResult);
            } catch Error(string memory reason) {
                console.log("Forward direction failed with reason:", reason);
            } catch {
                console.log("Forward direction failed");
            }
            
            try arbitrage.isProfitableDirection(TOKEN_A, TOKEN_B, testAmount, false) returns (bool reverseResult) {
                console.log("Reverse direction (B->A) profitable:", reverseResult);
            } catch Error(string memory reason) {
                console.log("Reverse direction failed with reason:", reason);
            } catch {
                console.log("Reverse direction failed");
            }
            
            // 手动计算反向套利
            console.log("=== Manual Calculation ===");
            
            // Pool A: TokenB = 200e18, TokenA = 100e18
            // Pool B: TokenB = 150e18, TokenA = 100e18
            uint256 poolA_TokenB = 200e18;
            uint256 poolA_TokenA = 100e18;
            uint256 poolB_TokenB = 150e18;
            uint256 poolB_TokenA = 100e18;
            
            // 在Pool A卖出1 TokenA得到的TokenB
            uint256 amountOut = (poolA_TokenB * testAmount * 997) / ((poolA_TokenA * 1000) + (testAmount * 997));
            console.log("Amount TokenB from Pool A:", amountOut);
            
            // 需要偿还给Pool B的TokenB
            uint256 amountToRepay = (poolB_TokenB * testAmount * 1000) / ((poolB_TokenA - testAmount) * 997) + 1;
            console.log("Amount TokenB to repay to Pool B:", amountToRepay);
            
            console.log("Profit:", amountOut > amountToRepay ? amountOut - amountToRepay : 0);
            console.log("Should be profitable:", amountOut > amountToRepay);
            
            // 调用合约的调试函数
            console.log("=== Contract Debug ===");
            try arbitrage.debugBasicInfo(TOKEN_A, TOKEN_B) returns (
                address pairA,
                address pairB,
                bool pairAExists,
                bool pairBExists
            ) {
                console.log("Contract - pairA:", pairA);
                console.log("Contract - pairB:", pairB);
                console.log("Contract - pairAExists:", pairAExists);
                console.log("Contract - pairBExists:", pairBExists);
            } catch {
                console.log("debugBasicInfo failed");
            }
            
            try arbitrage.debugReserves(TOKEN_A, TOKEN_B) returns (
                uint256 reserveTokenAInA,
                uint256 reserveTokenBInA,
                uint256 reserveTokenAInB,
                uint256 reserveTokenBInB
            ) {
                console.log("Contract - reserveTokenAInA:", reserveTokenAInA);
                console.log("Contract - reserveTokenBInA:", reserveTokenBInA);
                console.log("Contract - reserveTokenAInB:", reserveTokenAInB);
                console.log("Contract - reserveTokenBInB:", reserveTokenBInB);
            } catch {
                console.log("debugReserves failed");
            }
    }
     
     function analyzeReverseArbitrage(uint256 testAmount) external view {
         console.log("Analyzing REVERSE arbitrage (borrow from B, sell in A)");
         
         // 获取工厂合约地址
         address factoryAAddr = address(arbitrage.factoryA());
         address factoryBAddr = address(arbitrage.factoryB());
         address routerAAddr = arbitrage.routerA();
         
         // 获取交易对地址
         address pairA = IUniswapV2Factory(factoryAAddr).getPair(TOKEN_A, TOKEN_B);
         address pairB = IUniswapV2Factory(factoryBAddr).getPair(TOKEN_A, TOKEN_B);
         
         if (pairA == address(0) || pairB == address(0)) {
             console.log("One of the pairs does not exist!");
             return;
         }
         
         // 模拟从Pool B借出TokenA，在Pool A卖出获得TokenB
         address[] memory path = new address[](2);
         path[0] = TOKEN_A;
         path[1] = TOKEN_B;
         
         try IUniswapV2Router(routerAAddr).getAmountsOut(testAmount, path) returns (uint256[] memory amountsOut) {
             uint256 amountTokenBFromA = amountsOut[1];
             console.log("TokenB received from Pool A:", amountTokenBFromA);
             
             // 计算需要偿还给Pool B的TokenB数量
             (uint112 reserve0, uint112 reserve1,) = IUniswapV2Pair(pairB).getReserves();
             address token0 = IUniswapV2Pair(pairB).token0();
             
             console.log("Pair B token0:", token0);
             console.log("Pair B reserves:", reserve0, reserve1);
             
             // 确定TokenB在pairB中的储备量
             (uint112 reserveTokenB, uint112 reserveTokenA) = TOKEN_B == token0 
                 ? (reserve0, reserve1) 
                 : (reserve1, reserve0);
                 
             console.log("TokenA reserve in Pair B:", reserveTokenA);
             console.log("TokenB reserve in Pair B:", reserveTokenB);
             
             // 计算偿还数量 (包含0.3%手续费)
             uint256 numerator = uint256(reserveTokenB) * testAmount * 1000;
             uint256 denominator = (uint256(reserveTokenA) - testAmount) * 997;
             uint256 amountToRepayB = (numerator / denominator) + 1;
             
             console.log("Amount to repay to Pair B:", amountToRepayB);
             console.log("Potential profit (reverse):", amountTokenBFromA > amountToRepayB ? amountTokenBFromA - amountToRepayB : 0);
             console.log("Is profitable (reverse):", amountTokenBFromA > amountToRepayB);
             
         } catch Error(string memory reason) {
             console.log("getAmountsOut failed:", reason);
         } catch {
             console.log("getAmountsOut failed with unknown error");
         }
     }
    
    function analyzeArbitrage(uint256 testAmount) external view {
        console.log("Analyzing arbitrage for amount:", testAmount);
        
        // 获取工厂合约地址
        address factoryAAddr = address(arbitrage.factoryA());
        address factoryBAddr = address(arbitrage.factoryB());
        address routerBAddr = arbitrage.routerB();
        
        console.log("Factory A:", factoryAAddr);
        console.log("Factory B:", factoryBAddr);
        console.log("Router B:", routerBAddr);
        
        // 获取交易对地址
        address pairA = IUniswapV2Factory(factoryAAddr).getPair(TOKEN_A, TOKEN_B);
        address pairB = IUniswapV2Factory(factoryBAddr).getPair(TOKEN_A, TOKEN_B);
        
        console.log("Pair A:", pairA);
        console.log("Pair B:", pairB);
        
        if (pairA == address(0)) {
            console.log("Pair A does not exist!");
            return;
        }
        if (pairB == address(0)) {
            console.log("Pair B does not exist!");
            return;
        }
        
        // 模拟在池子B卖出TokenA获得TokenB
        address[] memory path = new address[](2);
        path[0] = TOKEN_A;
        path[1] = TOKEN_B;
        
        try IUniswapV2Router(routerBAddr).getAmountsOut(testAmount, path) returns (uint256[] memory amountsOut) {
            uint256 amountTokenBFromB = amountsOut[1];
            console.log("TokenB received from Pool B:", amountTokenBFromB);
            
            // 计算需要偿还给池子A的TokenB数量
            // 这里需要调用合约的内部函数，我们用近似计算
            (uint112 reserve0, uint112 reserve1,) = IUniswapV2Pair(pairA).getReserves();
            address token0 = IUniswapV2Pair(pairA).token0();
            
            console.log("Pair A token0:", token0);
            console.log("Pair A reserves:", reserve0, reserve1);
            
            // 确定TokenB在pairA中的储备量
            (uint112 reserveTokenB, uint112 reserveTokenA) = TOKEN_B == token0 
                ? (reserve0, reserve1) 
                : (reserve1, reserve0);
                
            console.log("TokenA reserve in Pair A:", reserveTokenA);
            console.log("TokenB reserve in Pair A:", reserveTokenB);
            
            // 计算偿还数量 (包含0.3%手续费)
            uint256 numerator = uint256(reserveTokenB) * testAmount * 1000;
            uint256 denominator = (uint256(reserveTokenA) - testAmount) * 997;
            uint256 amountToRepay = (numerator / denominator) + 1;
            
            console.log("Amount to repay to Pair A:", amountToRepay);
            console.log("Potential profit:", amountTokenBFromB > amountToRepay ? amountTokenBFromB - amountToRepay : 0);
            console.log("Is profitable:", amountTokenBFromB > amountToRepay);
            
        } catch Error(string memory reason) {
            console.log("getAmountsOut failed:", reason);
        } catch {
            console.log("getAmountsOut failed with unknown error");
        }
    }
}