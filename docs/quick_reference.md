# ============================================
# RWA FRAMEWORK - QUICK REFERENCE CARD
# ============================================
# Print this and keep it handy
# ============================================

```
╔══════════════════════════════════════════════════════════════════╗
║              REAL ESTATE RWA - QUICK REFERENCE                   ║
╠══════════════════════════════════════════════════════════════════╣
║                                                                  ║
║  ARCHITECTURE: Truth → TEV → FTH                                ║
║                                                                  ║
║  ┌─────────────┐    ┌─────────────┐    ┌─────────────┐         ║
║  │   TRUTH     │───▶│    TEV      │───▶│    FTH      │         ║
║  │   ENGINE    │    │ CALCULATOR  │    │  ENFORCER   │         ║
║  └─────────────┘    └─────────────┘    └─────────────┘         ║
║       │                   │                   │                 ║
║       ▼                   ▼                   ▼                 ║
║  Objective          Constrained         Enforcement             ║
║  Reality            Value               Actions                 ║
║                                                                  ║
╠══════════════════════════════════════════════════════════════════╣
║  TRUTH COMPONENTS (Layer 1)                                      ║
╠══════════════════════════════════════════════════════════════════╣
║                                                                  ║
║  Legal Truth       │ Deed, title, liens, zoning                 ║
║  Financial Truth   │ Rent roll, NOI, expenses                   ║
║  Physical Truth    │ Appraisal, inspection, environmental       ║
║  Control Truth     │ Who can sell, pledge, tokenize             ║
║                                                                  ║
║  Minimum Score: 800/1000                                         ║
║                                                                  ║
╠══════════════════════════════════════════════════════════════════╣
║  TEV CALCULATION (Layer 2)                                       ║
╠══════════════════════════════════════════════════════════════════╣
║                                                                  ║
║  TEV = MIN(                                                      ║
║    Appraised Value,                                              ║
║    Income Value (NOI / Cap Rate),                                ║
║    LTV-Capped Value,                                             ║
║    Encumbrance-Adjusted Value                                    ║
║  )                                                               ║
║                                                                  ║
║  Staleness: 30 days │ Deviation Alert: >5%                      ║
║                                                                  ║
╠══════════════════════════════════════════════════════════════════╣
║  FTH CONTROLS (Layer 3)                                          ║
╠══════════════════════════════════════════════════════════════════╣
║                                                                  ║
║  ✓ Mint permission      ✓ Collateral eligibility                ║
║  ✓ Transfer permission  ✓ LTV ceilings                          ║
║  ✓ Bridge permission    ✓ Redemption rights                     ║
║                                                                  ║
╠══════════════════════════════════════════════════════════════════╣
║  COMPLIANCE QUICK REFERENCE                                      ║
╠══════════════════════════════════════════════════════════════════╣
║                                                                  ║
║  506(b)  │ No ads, 35 non-accredited max, self-certify          ║
║  506(c)  │ Ads OK, accredited only, must verify                 ║
║  Reg S   │ Non-US only, offshore                                ║
║  Reg A   │ Mini-IPO, up to $75M, anyone can invest              ║
║                                                                  ║
║  Holding Period: 365 days (Reg D)                                ║
║  Form D Filing: 15 days after first sale                        ║
║  Max Investors (before 12g): 2,000                              ║
║                                                                  ║
╠══════════════════════════════════════════════════════════════════╣
║  LOCK TYPES                                                      ║
╠══════════════════════════════════════════════════════════════════╣
║                                                                  ║
║  0 │ NONE             │ No restrictions                         ║
║  1 │ COMPLIANCE_HOLD  │ KYC/AML investigation                   ║
║  2 │ COLLATERAL_LOCK  │ Pledged to lender                       ║
║  3 │ DISPUTE_FREEZE   │ Title or ownership dispute              ║
║  4 │ REGULATORY_HOLD  │ Regulatory investigation                ║
║  5 │ COURT_ORDER      │ Legal injunction                        ║
║                                                                  ║
╠══════════════════════════════════════════════════════════════════╣
║  ENFORCEMENT EVENTS                                              ║
╠══════════════════════════════════════════════════════════════════╣
║                                                                  ║
║  Event                    │ System Response                      ║
║  ─────────────────────────┼────────────────────────────────────  ║
║  Title dispute detected   │ Asset frozen                        ║
║  Lien added post-mint     │ TEV recalculated, LTV reduced       ║
║  Appraisal expires        │ Mint blocked                        ║
║  Unauthorized transfer    │ Transaction vetoed                  ║
║  Jurisdiction mismatch    │ Bridge denied                       ║
║  KYC expired             │ Purchases blocked, sales allowed     ║
║  Sanctioned address      │ Full freeze + SAR filing            ║
║                                                                  ║
╠══════════════════════════════════════════════════════════════════╣
║  KEY FUNCTIONS                                                   ║
╠══════════════════════════════════════════════════════════════════╣
║                                                                  ║
║  TruthEngine                                                     ║
║  ├── ingestLegalTruth()                                         ║
║  ├── ingestFinancialTruth()                                     ║
║  ├── ingestPhysicalTruth()                                      ║
║  ├── ingestControlTruth()                                       ║
║  ├── hasSufficientTruth()                                       ║
║  └── disputeTruth()                                             ║
║                                                                  ║
║  TEVCalculator                                                   ║
║  ├── calculateTEV()                                             ║
║  ├── getTEV()                                                   ║
║  └── isTEVValid()                                               ║
║                                                                  ║
║  FTHEnforcer                                                     ║
║  ├── canMint()                                                  ║
║  ├── canTransfer()                                              ║
║  ├── canBridge()                                                ║
║  ├── canPledgeAsCollateral()                                    ║
║  ├── lockAsset()                                                ║
║  └── createCollateralPosition()                                 ║
║                                                                  ║
╠══════════════════════════════════════════════════════════════════╣
║  EMERGENCY CONTACTS                                              ║
╠══════════════════════════════════════════════════════════════════╣
║                                                                  ║
║  System Admin:     [YOUR ADMIN HERE]                            ║
║  Legal Counsel:    [YOUR ATTORNEY HERE]                         ║
║  Compliance:       [YOUR COMPLIANCE OFFICER HERE]               ║
║  Technical:        [YOUR TECH LEAD HERE]                        ║
║                                                                  ║
║  Emergency Pause:  admin.pause() on all contracts               ║
║                                                                  ║
╚══════════════════════════════════════════════════════════════════╝
```
