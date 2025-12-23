# Regulation D Offering Playbook
## 506(b) and 506(c) Implementation Guide

---

# OVERVIEW

This playbook provides step-by-step instructions for conducting a Regulation D private placement using the RWA framework. It covers both Rule 506(b) and Rule 506(c) offerings.

---

## PART 1: CHOOSING YOUR EXEMPTION

### 506(b) vs 506(c) Decision Matrix

| Factor | 506(b) | 506(c) |
|--------|--------|--------|
| **General Solicitation** | ❌ Prohibited | ✅ Allowed |
| **Non-Accredited Investors** | ✅ Up to 35 | ❌ None |
| **Accreditation Verification** | Self-certification | Third-party verification |
| **Marketing** | Pre-existing relationships only | Open marketing |
| **Disclosure Requirements** | Higher for non-accredited | Standard |
| **Typical Use Case** | Friends & family, existing networks | Public marketing, crowdfunding platforms |

### Recommendation

- **Choose 506(b)** if:
  - You have existing investor relationships
  - You want flexibility to include some non-accredited investors
  - You want simpler verification requirements

- **Choose 506(c)** if:
  - You want to market broadly
  - You're using a platform or broker-dealer
  - All your investors are accredited anyway

---

## PART 2: PRE-OFFERING CHECKLIST

### Legal Structure Setup

```
□ Form single-purpose LLC in property state
□ Obtain EIN from IRS
□ Open LLC bank account
□ Draft Operating Agreement with:
  □ Token holder rights
  □ Distribution waterfall
  □ Transfer restrictions
  □ Voting provisions
  □ Buy-sell provisions
□ Transfer property deed to LLC
□ Record deed with county recorder
□ Obtain title insurance
```

### Property Due Diligence

```
□ Order appraisal from licensed appraiser
□ Obtain Phase I environmental (Phase II if needed)
□ Complete property inspection
□ Verify rent roll (if income property)
□ Obtain estoppel certificates from tenants
□ Review existing leases
□ Verify insurance coverage
□ Check property tax status
□ Confirm zoning compliance
□ Review HOA documents (if applicable)
```

### Token Infrastructure

```
□ Deploy TruthEngine contract
□ Deploy TEVCalculator contract
□ Deploy FTHEnforcer contract
□ Deploy RWAToken contract
□ Deploy ComplianceRegistry contract
□ Configure jurisdiction rules
□ Set up oracle data feeds
□ Complete smart contract audit
□ Test all enforcement scenarios
```

---

## PART 3: OFFERING DOCUMENT PREPARATION

### Private Placement Memorandum (PPM)

The PPM must include:

#### Cover Page
- Offering name
- Maximum offering amount
- Minimum investment
- Offering period
- Confidentiality notice
- Securities law disclaimer

#### Executive Summary
- Investment thesis
- Property overview
- Target returns
- Investment structure
- Use of proceeds

#### Risk Factors (CRITICAL)

Include all material risks:

```
REAL ESTATE RISKS
- Market value fluctuations
- Tenant defaults
- Property damage
- Environmental issues
- Zoning changes
- Interest rate changes
- Local economic conditions

TOKENIZATION RISKS
- Smart contract vulnerabilities
- Blockchain network risks
- Regulatory uncertainty
- Limited liquidity
- Technology obsolescence
- Cybersecurity risks

INVESTMENT STRUCTURE RISKS
- Single asset concentration
- Dependence on manager
- Limited control
- Potential conflicts of interest
- Dilution possibilities

REGULATORY RISKS
- Securities law compliance
- Tax law changes
- Real estate regulation changes
- AML/KYC requirements
```

#### Property Description
- Physical description
- Location analysis
- Tenant information
- Historical financials
- Market comparables

#### Financial Projections
- Pro forma operating statements
- Cash flow projections
- Sensitivity analysis
- Exit scenarios

#### Management
- Sponsor background
- Track record
- Compensation
- Conflicts of interest

#### Terms of the Offering
- Token economics
- Distribution policy
- Voting rights
- Transfer restrictions
- Redemption rights

#### Tax Considerations
- Pass-through treatment
- Depreciation
- 1031 exchange potential
- FIRPTA (foreign investors)
- State tax implications

### Subscription Agreement

Required investor representations:

```
I represent and warrant that:

□ I am acquiring securities for my own account for investment purposes only

□ I have received and reviewed the PPM and all exhibits

□ I understand this is a speculative investment with risk of total loss

□ I have the financial ability to bear the economic risk of this investment

□ I have adequate means of providing for my current needs and contingencies

□ I will not transfer securities except in compliance with applicable laws

□ [FOR 506(b)] I am an accredited investor as defined below, OR
  I am a sophisticated non-accredited investor and have been provided
  the disclosures required under Rule 502(b)

□ [FOR 506(c)] I am an accredited investor and have provided 
  third-party verification of my status

□ I am not a "bad actor" as defined in Rule 506(d)

□ The information I have provided is true and complete
```

### Operating Agreement Amendment

For token integration:

```
The following provisions are added to accommodate tokenized ownership:

1. TOKENIZED MEMBERSHIP INTERESTS
   Membership interests shall be represented by blockchain tokens
   issued under the RWA Token contract at address [ADDRESS].

2. TRANSFER RESTRICTIONS
   - Transfers require compliance with FTH Enforcer rules
   - 365-day holding period from initial purchase
   - Transferee must be whitelisted in Compliance Registry

3. VOTING
   - One token = one vote
   - Votes may be cast on-chain via governance contract
   - Off-chain votes require signed message

4. DISTRIBUTIONS
   - Distributions made quarterly in [USD/USDC]
   - Calculated pro rata based on token holdings
   - Subject to tax withholding requirements
```

---

## PART 4: COMPLIANCE SETUP

### Step 1: Configure Compliance Registry

```javascript
// Deploy ComplianceRegistry
const registry = await ComplianceRegistry.deploy();

// Create offering
await registry.createOffering(
    offeringId,
    RegulationType.REG_D_506C,  // or REG_D_506B
    ["US"],                      // Allowed jurisdictions
    ethers.utils.parseEther("5000000"),  // Max raise
    ethers.utils.parseEther("25000"),    // Min investment
    99,                          // Max investors
    365 * 24 * 60 * 60,         // Holding period (1 year)
    true                         // Accreditation required
);
```

### Step 2: KYC/AML Provider Integration

For 506(b) - Self-certification flow:
```
1. Investor completes subscription agreement
2. Investor self-certifies accreditation status
3. KYC provider verifies identity
4. Compliance officer reviews and approves
5. Investor added to whitelist
```

For 506(c) - Third-party verification flow:
```
1. Investor completes subscription agreement
2. Investor provides accreditation documentation
3. Third-party service verifies:
   - Tax returns (income test) OR
   - Net worth documentation OR
   - Professional certification
4. KYC provider verifies identity
5. Verification uploaded to chain
6. Investor added to whitelist
```

### Step 3: Investor Onboarding

```javascript
// Register investor with KYC
await registry.registerInvestor(
    investorAddress,
    identityHash,
    InvestorType.INDIVIDUAL,
    "US",
    365 * 24 * 60 * 60  // KYC validity
);

// Verify accreditation (506(c))
await registry.verifyAccreditation(
    investorAddress,
    AccreditationType.INCOME,  // or NET_WORTH, PROFESSIONAL
    documentHash,
    90 * 24 * 60 * 60  // 90 day validity
);

// Whitelist for offering
await registry.whitelistForOffering(offeringId, investorAddress);
```

---

## PART 5: SEC FILINGS

### Form D Filing

**Deadline: 15 days after first sale**

Required information:
- Issuer information
- Principal place of business
- Related persons (executives, directors, promoters)
- Industry group
- Issuer size
- Federal exemption claimed (506(b) or 506(c))
- Type of filing (new, amendment)
- Offering details
- Sales compensation
- Offering and sales amounts
- Investors

**Filing Method: EDGAR**

### State Blue Sky Filings

Most states require notice filings for Reg D offerings:

| State | Filing | Fee | Notes |
|-------|--------|-----|-------|
| CA | Notice | ~$300 | Within 15 days |
| NY | Notice | ~$1,200 | Before sale |
| TX | Notice | ~$500 | Within 15 days |
| FL | Notice | ~$1,000 | Before sale |

**Tip:** Use a service like BlueMatrix or a securities attorney for multi-state filings.

---

## PART 6: TOKEN ISSUANCE

### Step 1: Ingest Truth Data

```javascript
// Record deed with Truth Engine
await truthEngine.ingestLegalTruth(
    propertyId,
    deedHash,
    legalDescriptionHash,
    "CA",  // jurisdiction
    "123-456-789",  // parcel number
    [],  // no liens
    recordingTimestamp,
    oracleSignature
);

// Record financial truth
await truthEngine.ingestFinancialTruth(
    propertyId,
    ethers.utils.parseEther("100000"),  // annual rent
    ethers.utils.parseEther("30000"),   // operating expenses
    ethers.utils.parseEther("15000"),   // property taxes
    ethers.utils.parseEther("5000"),    // insurance
    600,  // 6% cap rate
    oracleSignature
);

// Record physical truth
await truthEngine.ingestPhysicalTruth(
    propertyId,
    ethers.utils.parseEther("1000000"),  // appraised value
    Date.now() + (180 * 24 * 60 * 60 * 1000),  // 6 month expiry
    inspectionHash,
    environmentalHash,
    2,  // tenant occupied
    oracleSignature
);
```

### Step 2: Calculate TEV

```javascript
// Calculate and store TEV
const tev = await tevCalculator.calculateTEV(propertyId);
console.log("TEV:", ethers.utils.formatEther(tev));

// Verify TEV is valid
const isValid = await tevCalculator.isTEVValid(propertyId);
require(isValid, "TEV not valid");
```

### Step 3: Deploy Token

```javascript
// Deploy RWA Token
const token = await RWAToken.deploy(
    "Property 123 Main St",
    "P123MAIN",
    propertyId,
    fthEnforcer.address
);

// Set max supply based on TEV
await fthEnforcer.setMaxMintableSupply(
    propertyId,
    ethers.utils.parseEther("1000000")  // $1M in tokens
);

// Configure transfer restrictions
await fthEnforcer.setTransferRestrictions(
    propertyId,
    true,   // restricted
    [],     // allowed recipients (empty = whitelist only)
    365 * 24 * 60 * 60,  // 1 year holding
    0,      // no max transfer
    false   // no additional approval needed
);
```

### Step 4: Mint to Investors

```javascript
// For each investor subscription:
async function processSubscription(investor, amount) {
    // Verify investor is whitelisted
    const canInvest = await registry.canInvest(offeringId, investor, amount);
    require(canInvest.allowed, canInvest.reason);
    
    // Verify FTH allows mint
    const canMint = await fthEnforcer.canMint(propertyId, amount, issuer);
    require(canMint.allowed, canMint.reason);
    
    // Mint tokens
    await token.mint(investor, amount);
    
    // Record in compliance registry
    // ... additional bookkeeping
}
```

---

## PART 7: POST-OFFERING OBLIGATIONS

### Ongoing Compliance

| Task | Frequency | Responsible |
|------|-----------|-------------|
| Investor KYC refresh | Annual | Compliance |
| Accreditation re-verify | 90 days | Compliance |
| TEV recalculation | Quarterly | Issuer |
| Financial reporting | Quarterly | Issuer |
| Form D amendment | Material changes | Legal |
| Distribution payments | Per terms | Issuer |

### Investor Communications

Required disclosures:
- Quarterly financial updates
- Annual K-1 tax documents
- Material event notifications
- Distribution statements

### Record Keeping

Maintain for minimum 5 years:
- All subscription agreements
- Accreditation verification documents
- KYC/AML records
- Investor communications
- Transaction records
- Form D and state filings

---

## PART 8: EXIT STRATEGIES

### Option 1: Property Sale

```
1. Board/member vote to sell (if required)
2. Marketing process
3. Sale closing
4. Net proceeds calculation
5. Token redemption at pro rata
6. Token burning
7. LLC dissolution
8. Final K-1s issued
```

### Option 2: Refinancing

```
1. New loan obtained
2. Existing obligations paid
3. Excess proceeds distributed
4. Tokens remain outstanding
5. Operations continue
```

### Option 3: Secondary Sale (Limited)

```
1. Seller finds qualified buyer
2. Buyer completes KYC/accreditation
3. Buyer whitelisted in registry
4. 365-day holding period verified
5. FTH transfer check passes
6. Transfer executed
7. New holder recorded
```

---

## APPENDICES

### A: Sample Timeline

| Week | Activity |
|------|----------|
| 1-2 | Form LLC, transfer property |
| 3-4 | Due diligence (appraisal, Phase I, etc.) |
| 5-6 | Draft PPM and subscription docs |
| 7-8 | Legal review and finalization |
| 9-10 | Smart contract deployment and testing |
| 11 | Compliance registry setup |
| 12 | Begin investor outreach (506(c)) or contact existing relationships (506(b)) |
| 13-16 | Investor onboarding and subscriptions |
| 17 | File Form D |
| 18 | First token minting |
| 19+ | Ongoing operations |

### B: Cost Estimates

| Item | Estimated Cost |
|------|----------------|
| LLC formation | $500-1,500 |
| Legal (PPM, subscription docs) | $15,000-50,000 |
| Appraisal | $2,000-5,000 |
| Phase I Environmental | $2,000-4,000 |
| Title insurance | Varies by value |
| Smart contract audit | $20,000-50,000 |
| Form D filing | $0 (SEC) |
| State filings | $5,000-15,000 total |
| KYC/AML platform | $5,000-20,000/year |
| Accreditation verification | $50-100/investor |

### C: Service Provider Directory

| Category | Examples |
|----------|----------|
| Securities counsel | [Your attorney here] |
| Real estate counsel | [Your attorney here] |
| Appraisers | [Licensed appraisers] |
| Environmental | [Phase I providers] |
| KYC/AML | Jumio, Onfido, Persona |
| Accreditation verification | VerifyInvestor, Parallel Markets |
| Smart contract audit | Trail of Bits, OpenZeppelin |
| Transfer agent | [Registered transfer agents] |

---

*This playbook is for informational purposes only. Consult qualified legal counsel before conducting any securities offering.*
