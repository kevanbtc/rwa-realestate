const hre = require("hardhat");

async function main() {
  console.log("🚀 Deploying RWA Framework contracts...\n");

  const [deployer] = await hre.ethers.getSigners();
  console.log("Deploying with account:", deployer.address);
  console.log("Account balance:", (await deployer.provider.getBalance(deployer.address)).toString());
  console.log("");

  // ============================================
  // 1. Deploy TruthEngine
  // ============================================
  console.log("1️⃣ Deploying TruthEngine...");
  const TruthEngine = await hre.ethers.getContractFactory("TruthEngine");
  const truthEngine = await TruthEngine.deploy();
  await truthEngine.waitForDeployment();
  const truthEngineAddress = await truthEngine.getAddress();
  console.log("   TruthEngine deployed to:", truthEngineAddress);

  // ============================================
  // 2. Deploy TEVCalculator
  // ============================================
  console.log("2️⃣ Deploying TEVCalculator...");
  const TEVCalculator = await hre.ethers.getContractFactory("TEVCalculator");
  const tevCalculator = await TEVCalculator.deploy(truthEngineAddress);
  await tevCalculator.waitForDeployment();
  const tevCalculatorAddress = await tevCalculator.getAddress();
  console.log("   TEVCalculator deployed to:", tevCalculatorAddress);

  // ============================================
  // 3. Deploy FTHEnforcer
  // ============================================
  console.log("3️⃣ Deploying FTHEnforcer...");
  const FTHEnforcer = await hre.ethers.getContractFactory("FTHEnforcer");
  const fthEnforcer = await FTHEnforcer.deploy(truthEngineAddress, tevCalculatorAddress);
  await fthEnforcer.waitForDeployment();
  const fthEnforcerAddress = await fthEnforcer.getAddress();
  console.log("   FTHEnforcer deployed to:", fthEnforcerAddress);

  // ============================================
  // 4. Deploy CountyRecorderOracle
  // ============================================
  console.log("4️⃣ Deploying CountyRecorderOracle...");
  const CountyRecorderOracle = await hre.ethers.getContractFactory("CountyRecorderOracle");
  const countyRecorderOracle = await CountyRecorderOracle.deploy();
  await countyRecorderOracle.waitForDeployment();
  const countyRecorderOracleAddress = await countyRecorderOracle.getAddress();
  console.log("   CountyRecorderOracle deployed to:", countyRecorderOracleAddress);

  // ============================================
  // 5. Deploy ComplianceRegistry
  // ============================================
  console.log("5️⃣ Deploying ComplianceRegistry...");
  const ComplianceRegistry = await hre.ethers.getContractFactory("ComplianceRegistry");
  const complianceRegistry = await ComplianceRegistry.deploy();
  await complianceRegistry.waitForDeployment();
  const complianceRegistryAddress = await complianceRegistry.getAddress();
  console.log("   ComplianceRegistry deployed to:", complianceRegistryAddress);

  // ============================================
  // 6. Configure Roles
  // ============================================
  console.log("\n⚙️ Configuring roles...");

  // Grant oracle role to deployer (for testing)
  const ORACLE_ROLE = hre.ethers.keccak256(hre.ethers.toUtf8Bytes("ORACLE_ROLE"));
  const TITLE_COMPANY_ROLE = hre.ethers.keccak256(hre.ethers.toUtf8Bytes("TITLE_COMPANY_ROLE"));
  const APPRAISER_ROLE = hre.ethers.keccak256(hre.ethers.toUtf8Bytes("APPRAISER_ROLE"));
  const AUDITOR_ROLE = hre.ethers.keccak256(hre.ethers.toUtf8Bytes("AUDITOR_ROLE"));

  await truthEngine.grantRole(ORACLE_ROLE, deployer.address);
  await truthEngine.grantRole(TITLE_COMPANY_ROLE, deployer.address);
  await truthEngine.grantRole(APPRAISER_ROLE, deployer.address);
  await truthEngine.grantRole(AUDITOR_ROLE, deployer.address);
  console.log("   TruthEngine roles configured");

  // Add deployer as trusted oracle
  await truthEngine.addTrustedOracle(deployer.address);
  console.log("   Deployer added as trusted oracle");

  // ============================================
  // Summary
  // ============================================
  console.log("\n" + "=".repeat(60));
  console.log("📋 DEPLOYMENT SUMMARY");
  console.log("=".repeat(60));
  console.log(`TruthEngine:          ${truthEngineAddress}`);
  console.log(`TEVCalculator:        ${tevCalculatorAddress}`);
  console.log(`FTHEnforcer:          ${fthEnforcerAddress}`);
  console.log(`CountyRecorderOracle: ${countyRecorderOracleAddress}`);
  console.log(`ComplianceRegistry:   ${complianceRegistryAddress}`);
  console.log("=".repeat(60));
  console.log("\n✅ Deployment complete!");

  // ============================================
  // Save addresses to file
  // ============================================
  const fs = require("fs");
  const deploymentInfo = {
    network: hre.network.name,
    deployer: deployer.address,
    timestamp: new Date().toISOString(),
    contracts: {
      TruthEngine: truthEngineAddress,
      TEVCalculator: tevCalculatorAddress,
      FTHEnforcer: fthEnforcerAddress,
      CountyRecorderOracle: countyRecorderOracleAddress,
      ComplianceRegistry: complianceRegistryAddress,
    },
  };

  const fileName = `deployment-${hre.network.name}-${Date.now()}.json`;
  fs.writeFileSync(
    `./deployments/${fileName}`,
    JSON.stringify(deploymentInfo, null, 2)
  );
  console.log(`\n📁 Deployment info saved to ./deployments/${fileName}`);

  // ============================================
  // Verification instructions
  // ============================================
  if (hre.network.name !== "hardhat" && hre.network.name !== "localhost") {
    console.log("\n📝 To verify contracts on Etherscan:");
    console.log(`npx hardhat verify --network ${hre.network.name} ${truthEngineAddress}`);
    console.log(`npx hardhat verify --network ${hre.network.name} ${tevCalculatorAddress} ${truthEngineAddress}`);
    console.log(`npx hardhat verify --network ${hre.network.name} ${fthEnforcerAddress} ${truthEngineAddress} ${tevCalculatorAddress}`);
    console.log(`npx hardhat verify --network ${hre.network.name} ${countyRecorderOracleAddress}`);
    console.log(`npx hardhat verify --network ${hre.network.name} ${complianceRegistryAddress}`);
  }
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });
