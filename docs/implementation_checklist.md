# RWA Implementation Checklist

> Step-by-step guide to deploying your first tokenized property

## Phase 1: Legal Setup (Week 1-2)

### Entity Formation
- [ ] Form single-purpose LLC/SPV for property
- [ ] Obtain EIN
- [ ] Open bank account
- [ ] Draft operating agreement with token holder rights
- [ ] File state qualification (if needed)

### Securities Compliance
- [ ] Select exemption: 506(b) / 506(c) / Reg S / Reg A
- [ ] Engage securities attorney
- [ ] Prepare offering documents:
  - [ ] Private Placement Memorandum (PPM)
  - [ ] Subscription Agreement
  - [ ] Operating Agreement
  - [ ] Investor Questionnaire
- [ ] Set up investor accreditation process

## Phase 2: Property Due Diligence (Week 2-3)

### Legal Truth
- [ ] Obtain preliminary title report
- [ ] Review deed and chain of title
- [ ] Identify all liens and encumbrances
- [ ] Verify zoning compliance
- [ ] Check for environmental issues
- [ ] Confirm insurance coverage

### Financial Truth
- [ ] Collect 3 years of financials (if available)
- [ ] Verify current rent roll
- [ ] Review all leases
- [ ] Calculate actual NOI
- [ ] Identify deferred maintenance
- [ ] Project capital expenditures

### Physical Truth
- [ ] Order MAI appraisal
- [ ] Conduct property inspection
- [ ] Environmental Phase I
- [ ] Engineering report (if needed)
- [ ] Survey review

## Phase 3: Technical Setup (Week 3-4)

### Smart Contract Deployment
- [ ] Clone RWA-Framework repository
- [ ] Configure `.env` file
- [ ] Deploy to testnet
- [ ] Test all flows
- [ ] Security audit (required for mainnet)
- [ ] Deploy to mainnet

### Oracle Configuration
- [ ] Configure county recorder endpoint
- [ ] Set up appraisal oracle
- [ ] Configure title company feed
- [ ] Deploy Rust oracle daemon
- [ ] Test truth ingestion

### Compliance Registry
- [ ] Configure KYC provider
- [ ] Set up accreditation verification
- [ ] Configure sanctions screening
- [ ] Set offering parameters
- [ ] Test investor flows

## Phase 4: Launch Preparation (Week 4-5)

### Token Configuration
- [ ] Define token parameters:
  - [ ] Total supply
  - [ ] Minimum investment
  - [ ] Offering cap
- [ ] Set compliance rules:
  - [ ] Holding period
  - [ ] Max investors
  - [ ] Transfer restrictions

### Truth Ingestion
- [ ] Ingest legal truth (deed, title)
- [ ] Ingest financial truth (rent roll, NOI)
- [ ] Ingest physical truth (appraisal)
- [ ] Ingest control truth (authorized signers)
- [ ] Verify truth score >= 800

### TEV Calculation
- [ ] Submit oracle values
- [ ] Verify TEV calculation
- [ ] Confirm deviation < 5%
- [ ] Document methodology

## Phase 5: Offering Launch (Week 5-6)

### SEC Filing
- [ ] File Form D (15 days after first sale)
- [ ] State Blue Sky filings
- [ ] Document all filings

### Investor Onboarding
- [ ] Open investor portal
- [ ] Begin KYC/AML verification
- [ ] Process subscriptions
- [ ] Mint tokens to investors
- [ ] Send confirmation documents

### Banking (if applicable)
- [ ] Submit collateral term sheet
- [ ] Complete bank due diligence
- [ ] Execute loan documents
- [ ] Record UCC-1 financing statement
- [ ] Create collateral position on-chain

## Phase 6: Ongoing Operations

### Monthly
- [ ] Update financial truth (rent collection)
- [ ] Review compliance registry
- [ ] Check for expired KYC
- [ ] Monitor lien alerts
- [ ] Distribute income to token holders

### Quarterly
- [ ] Refresh NOI calculation
- [ ] Review TEV deviation
- [ ] Update investor communications
- [ ] File any required reports

### Annual
- [ ] Order new appraisal
- [ ] Renew title insurance
- [ ] Update legal truth
- [ ] Annual investor meeting
- [ ] K-1 distribution
- [ ] Blue Sky renewals

---

## Quick Deployment Commands

```bash
# 1. Initial setup
git clone <repo>
cd RWA-Framework
npm install

# 2. Configure
cp .env.example .env
# Edit .env with your keys

# 3. Compile
npx hardhat compile

# 4. Test
npx hardhat test

# 5. Deploy to testnet
npx hardhat run scripts/deploy.js --network sepolia

# 6. Deploy to mainnet (after audit)
npx hardhat run scripts/deploy.js --network mainnet

# 7. Start oracle daemon
cargo build --release
cargo run --release
```

---

## Common Issues

| Issue | Solution |
|-------|----------|
| Truth score too low | Add missing truth components |
| TEV deviation high | Wait for oracle convergence or investigate |
| KYC provider timeout | Check API keys and rate limits |
| Transfer rejected | Verify holding period and compliance |
| Collateral locked | Cannot transfer pledged assets |

---

## Emergency Procedures

### Freeze All Operations
```solidity
// Admin calls
truthEngine.pause();
tevCalculator.pause();
fthEnforcer.pause();
rwaToken.pause();
```

### Dispute Property
```solidity
// Anyone with evidence calls
truthEngine.disputeTruth(propertyId, TruthType.Legal, "Title dispute evidence");
```

### Emergency Contact Chain
1. Technical issue → Tech Lead
2. Compliance issue → Compliance Officer
3. Legal issue → Securities Attorney
4. Regulatory inquiry → Legal Counsel + Board

---

**Remember: When in doubt, freeze and investigate.**
