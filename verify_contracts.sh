#!/bin/bash

# 批量验证已部署的合约
# 使用最新部署的合约地址

echo "🔍 开始验证合约..."

# 合约地址
WETH="0x5A4551C465E7fD0C20Ef528BB413cddDf98024D4"
TOKEN_A="0xb6e00885FF51992eF0D05356828c3e29E1e95Ee7"
TOKEN_B="0x9C301a7832aA97989D7a19D31Bc71E9f7e31fc33"
FACTORY_A="0x76774F35f77167476Def04691C1a5de33Bb380f8"
ROUTER_A="0x2120E056df6b184a82364729E970F2824CdD8c8a"
FACTORY_B="0x59c6b90fAc3583Ef6d6EE5e184D575effdf34De1"
ROUTER_B="0xc6932BB987d8c854689ee3dBCCAB86CCE1EE38F2"

# 部署者地址
DEPLOYER="0x4b02cf9c2b8a8edde9c21670e1c75ab2beaa7816"

# 验证WETH合约
echo "🔍 验证WETH合约..."
forge verify-contract $WETH src/WETH.sol:WETH9 \
    --chain sepolia \
    --constructor-args $(cast abi-encode "constructor()" "") \
    --watch

# 验证TokenA合约
echo "🔍 验证TokenA合约..."
forge verify-contract $TOKEN_A src/MyErc20.sol:MyErc20 \
    --chain sepolia \
    --constructor-args $(cast abi-encode "constructor(string,string,uint256)" "TokenA" "TKA" "1000000000000000000000000") \
    --watch

# 验证TokenB合约
echo "🔍 验证TokenB合约..."
forge verify-contract $TOKEN_B src/MyErc20.sol:MyErc20 \
    --chain sepolia \
    --constructor-args $(cast abi-encode "constructor(string,string,uint256)" "TokenB" "TKB" "1000000000000000000000000") \
    --watch

echo "🔍 验证FactoryA..."
forge ve rif--etherscan-api-keyy-ETHERSCAN_contracACTORY_A src/uniswap-v2-core/UniswapV2Factory.sol:UniswapV2Factory \
    --chain sepolia \
    --constructor-args $(cast abi-encode "constructor(address)" "$DEPLOYER") \
    --watch

echo "🔍 验证RouterA..."
forge verify-contract $ROUTER_A src/uniswap-v2-pe--etherscan-api-key rETHERSCAN_iphery/wapV2Router02.sol:UniswapV2Router02 \
    --chain sepolia \
    --constructor-args $(cast abi-encode "constructor(address,address)" "$FACTORY_A" "$WETH") \
    --watch

echo "🔍 验证FactoryB..."
forge verify-contract $FACTORY_B src/uniswap-v2-core/UniswapV2Factory.sol:UniswapV2Factory \
    --chain sepolia \
    --constructor-args $(cast abi-encode "constructor(address)" "$DEPLOYER") \
    --watch

echo "🔍 验证RouterB..."
forge verify-contract $ROUTER_B src/uniswap-v2-periphery/UniswapV2Router02.sol:UniswapV2Router02 \
    --chain sepolia \
    --constructor-args $(cast abi-encode "constructor(address,address)" "$FACTORY_B" "$WETH") \
    --watch

echo "🎉 所有合约验证完成！"

echo ""
echo "📋 合约地址汇总："
echo "WETH: $WETH"
echo "TokenA (TKA): $TOKEN_A"
echo "TokenB (TKB): $TOKEN_B"
echo "FactoryA: $FACTORY_A"
echo "RouterA: $ROUTER_A"
echo "FactoryB: $FACTORY_B"
echo "RouterB: $ROUTER_B"
echo ""
echo "🔗 在Sepolia Etherscan上查看："
echo "https://sepolia.etherscan.io/address/$WETH"
echo "https://sepolia.etherscan.io/address/$TOKEN_A"
echo "https://sepolia.etherscan.io/address/$TOKEN_B"
echo "https://sepolia.etherscan.io/address/$FACTORY_A"
echo "https://sepolia.etherscan.io/address/$ROUTER_A"
echo "https://sepolia.etherscan.io/address/$FACTORY_B"
echo "https://sepolia.etherscan.io/address/$ROUTER_B"