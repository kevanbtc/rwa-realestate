# Real Estate RWA Framework
## Truth → TEV → FTH Enforcement Architecture

**Bank-Grade | Compliance-First | Cookie-Cutter Deployable**

---

## Quick Start

```bash
# 1. Install dependencies
npm install

# 2. Configure environment
cp .env.example .env

# 3. Deploy contracts (testnet)
npx hardhat run scripts/deploy.js --network sepolia

# 4. Start truth engine
cargo run --release --bin truth-engine

# 5. Launch compliance dashboard
npm run dashboard
```

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────┐
│                    REAL ESTATE RWA STACK                        │
├─────────────────────────────────────────────────────────────────┤
│  Layer 4: Applications                                          │
│  ├── Investor Portal                                            │
│  ├── Bank Collateral Interface                                  │
│  └── Compliance Dashboard                                       │
├─────────────────────────────────────────────────────────────────┤
│  Layer 3: FTH (Financial Truth Hooks)                          │
│  ├── Mint/Burn Control                                          │
│  ├── Transfer Restrictions                                      │
│  ├── Collateral Locks                                           │
│  └── Automated Enforcement                                      │
├─────────────────────────────────────────────────────────────────┤
│  Layer 2: TEV (Truth-Enforced Value)                           │
│  ├── Multi-Oracle Valuation                                     │
│  ├── LTV Calculations                                           │
│  ├── Deviation Detection                                        │
│  └── Stale Data Handling                                        │
├─────────────────────────────────────────────────────────────────┤
│  Layer 1: Truth Engine                                          │
│  ├── County Recorder Oracle                                     │
│  ├── Title Insurance Feed                                       │
│  ├── Appraisal Ingestion                                        │
│  └── Legal Wrapper Verification                                 │
└─────────────────────────────────────────────────────────────────┘
```

---

## Project Structure

```
RWA-Framework/
├── contracts/           # Solidity smart contracts
├── src/                 # Rust truth engine
├── compliance/          # Regulatory playbooks
├── templates/           # Legal & bank templates
├── oracles/             # Oracle integrations
├── scenarios/           # Common use cases
├── tests/               # Test suites
└── docs/                # Documentation
```

---

## Compliance Coverage

| Regulation | Status | Implementation |
|------------|--------|----------------|
| SEC Reg D 506(b) | ✅ | Accredited investor checks |
| SEC Reg D 506(c) | ✅ | Verification required |
| SEC Reg S | ✅ | Non-US investor path |
| AML/BSA | ✅ | KYC integration |
| OFAC | ✅ | Sanctions screening |
| UCC Article 8 | ✅ | Security entitlement |
| UCC Article 9 | ✅ | Secured transactions |
| State Blue Sky | ✅ | Per-state filing |
| FIRPTA | ✅ | Foreign investor tax |
| Basel III/IV | ✅ | Bank collateral ready |

---

## File Reference

### Core Contracts
| File | Purpose |
|------|---------|
| `contracts/core/TruthEngine.sol` | Layer 1 - Objective truth ingestion & verification |
| `contracts/core/TEVCalculator.sol` | Layer 2 - Multi-oracle value calculation |
| `contracts/core/FTHEnforcer.sol` | Layer 3 - Enforcement hooks (mint/transfer/collateral) |
| `contracts/token/RWAToken.sol` | ERC20 with FTH-gated operations |
| `contracts/oracles/CountyRecorderOracle.sol` | Title & deed verification oracle |
| `contracts/compliance/ComplianceRegistry.sol` | KYC/AML/Accreditation tracking |

### Templates & Playbooks
| File | Purpose |
|------|---------|
| `templates/bank/collateral_term_sheet.md` | Bank-ready collateral documentation |
| `compliance/playbooks/reg_d_playbook.md` | Step-by-step Reg D offering guide |
| `compliance/rules/compliance_rules.yaml` | Central compliance rules engine |

### Scenarios
| File | Purpose |
|------|---------|
| `scenarios/common_scenarios.yaml` | 10 standard use cases with flows |
| `scenarios/creative_edge_cases.yaml` | 15 attack vectors & edge cases analyzed |

### Quick Reference
| File | Purpose |
|------|---------|
| `docs/quick_reference.md` | Print-friendly cheat sheet |

---

## License

Proprietary - All Rights Reserved
