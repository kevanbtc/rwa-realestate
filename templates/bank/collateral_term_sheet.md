# Bank-Ready Collateral Term Sheet Template
# Real Estate RWA - Truth-Anchored Collateral

---

## COLLATERAL TERM SHEET

### CONFIDENTIAL - FOR DISCUSSION PURPOSES ONLY

---

## SECTION 1: TRANSACTION OVERVIEW

| Field | Value |
|-------|-------|
| **Transaction Type** | Real Estate Tokenized Asset Collateral |
| **Property ID** | [PROPERTY_ID_HASH] |
| **Token Contract** | [CONTRACT_ADDRESS] |
| **Issuer/Borrower** | [LEGAL_ENTITY_NAME] |
| **Lender** | [BANK_NAME] |
| **Proposed Loan Amount** | $[AMOUNT] |
| **Term** | [X] months |
| **Interest Rate** | [X]% per annum |

---

## SECTION 2: COLLATERAL DESCRIPTION

### 2.1 Underlying Real Property

| Field | Value |
|-------|-------|
| **Property Address** | [FULL_ADDRESS] |
| **Parcel Number (APN)** | [APN_NUMBER] |
| **Property Type** | [Residential/Commercial/Industrial/Mixed] |
| **Legal Description** | [LOT_BLOCK_METES_BOUNDS] |
| **Jurisdiction** | [COUNTY], [STATE] |
| **Zoning** | [ZONING_CODE] |

### 2.2 Ownership Structure

| Field | Value |
|-------|-------|
| **Title Holder** | [LLC_NAME] |
| **Entity Type** | Single Purpose LLC |
| **State of Formation** | [STATE] |
| **Formation Date** | [DATE] |
| **EIN** | [XX-XXXXXXX] |
| **Registered Agent** | [AGENT_NAME_ADDRESS] |

### 2.3 Token Representation

| Field | Value |
|-------|-------|
| **Token Standard** | ERC-20 |
| **Token Name** | [TOKEN_NAME] |
| **Token Symbol** | [SYMBOL] |
| **Total Supply** | [AMOUNT] |
| **Tokens as Collateral** | [AMOUNT] ([X]%) |
| **Blockchain** | [Ethereum/Polygon/etc.] |
| **Contract Address** | [0x...] |

---

## SECTION 3: TRUTH-ENFORCED VALUATION (TEV)

### 3.1 Valuation Summary

| Component | Value | Source |
|-----------|-------|--------|
| **Appraised Value** | $[AMOUNT] | [APPRAISER_NAME], [DATE] |
| **Income Value** | $[AMOUNT] | NOI / Cap Rate calculation |
| **LTV-Capped Value** | $[AMOUNT] | [X]% of Appraised |
| **Encumbrance-Adjusted** | $[AMOUNT] | After senior liens |
| **Final TEV** | **$[AMOUNT]** | Minimum of above |

### 3.2 TEV Calculation Detail

```
APPRAISED VALUE:           $[AMOUNT]
  Source: [APPRAISER_NAME] - License #[NUMBER]
  Appraisal Date: [DATE]
  Appraisal Expiry: [DATE]
  Appraisal Method: [Sales Comparison/Income/Cost]

INCOME VALUE:              $[AMOUNT]
  Gross Rent:              $[ANNUAL_RENT]
  Less Operating Expenses: $[OPEX]
  Net Operating Income:    $[NOI]
  Cap Rate Applied:        [X]%
  Calculated Value:        NOI / Cap Rate = $[AMOUNT]

LTV-CAPPED VALUE:          $[AMOUNT]
  Jurisdictional Cap:      [X]%
  Calculation:             Appraised × [X]% = $[AMOUNT]

ENCUMBRANCE ADJUSTMENT:    $[AMOUNT]
  Prior Liens:             $[AMOUNT] (if any)
  Reduction Applied:       [X]%
  Adjusted Value:          $[AMOUNT]

═══════════════════════════════════════════════════
FINAL TEV:                 $[AMOUNT]
═══════════════════════════════════════════════════
```

### 3.3 TEV Verification On-Chain

| Parameter | Contract | Function |
|-----------|----------|----------|
| TEV Amount | TEVCalculator | `getTEV(propertyId)` |
| TEV Validity | TEVCalculator | `isTEVValid(propertyId)` |
| TEV Details | TEVCalculator | `getTEVDetails(propertyId)` |
| Truth Score | TruthEngine | `getTruthScore(propertyId)` |

---

## SECTION 4: LOAN PARAMETERS

### 4.1 Loan Structure

| Parameter | Value |
|-----------|-------|
| **Loan Amount** | $[AMOUNT] |
| **Loan-to-Value (LTV)** | [X]% |
| **Maximum LTV** | [X]% |
| **Liquidation LTV** | [X]% |
| **Interest Rate** | [X]% per annum |
| **Interest Type** | [Fixed/Floating] |
| **Amortization** | [Interest-only/Amortizing] |
| **Term** | [X] months |
| **Prepayment** | [Terms] |

### 4.2 LTV Monitoring

The FTH Enforcer contract continuously monitors LTV:

| Trigger | Action |
|---------|--------|
| LTV > [X]% (Warning) | Notification to Borrower |
| LTV > [X]% (Margin Call) | Require additional collateral |
| LTV > [X]% (Liquidation) | Initiate collateral liquidation |
| TEV Stale (>30 days) | Require new appraisal |
| Truth Disputed | Freeze operations |

### 4.3 Margin Call Mechanics

```
If LTV exceeds [X]%:
  
  Option A: Add Collateral
    - Additional tokens pledged
    - Additional cash deposit
    - Cross-collateralization
    
  Option B: Reduce Principal
    - Partial loan repayment
    - Principal reduction to restore LTV
    
  Timeline: [X] business days to cure
```

---

## SECTION 5: COLLATERAL CONTROL

### 5.1 Token Custody

| Aspect | Implementation |
|--------|----------------|
| **Custody Method** | Smart contract lock |
| **Lock Contract** | FTHEnforcer |
| **Lock Type** | COLLATERAL_LOCK |
| **Unlock Authority** | Lender + Loan Repayment |

### 5.2 Control Restrictions

During the loan term, the following are **BLOCKED**:

- ❌ Token transfers out of lock
- ❌ Additional encumbrances on tokens
- ❌ Cross-chain bridging
- ❌ Token burning
- ❌ Underlying property sale (without lender consent)

The following are **PERMITTED**:

- ✅ Rent distributions to Borrower
- ✅ Refinancing with lender consent
- ✅ Property management operations
- ✅ TEV recalculation

### 5.3 On-Chain Enforcement

```solidity
// Collateral position created:
FTHEnforcer.createCollateralPosition(
    propertyId,
    lenderAddress,
    loanAmount,
    maxLTV,
    liquidationLTV
);

// Asset locked:
assetLocks[propertyId] = AssetLock({
    lockType: LockType.COLLATERAL_LOCK,
    lockedBy: lenderAddress,
    unlockTime: type(uint256).max  // Until repayment
});
```

---

## SECTION 6: TRUTH VERIFICATION

### 6.1 Required Truth Inputs

| Truth Type | Status | Last Verified | Expiry |
|------------|--------|---------------|--------|
| **Deed Record** | ✅ Valid | [DATE] | [DATE] |
| **Title Search** | ✅ Clear | [DATE] | [DATE] |
| **Appraisal** | ✅ Current | [DATE] | [DATE] |
| **Rent Roll** | ✅ Verified | [DATE] | [DATE] |
| **Insurance** | ✅ Active | [DATE] | [DATE] |
| **Environmental** | ✅ Phase I Clear | [DATE] | N/A |

### 6.2 Truth Score

| Component | Points | Max |
|-----------|--------|-----|
| Legal Truth | [X] | 300 |
| Financial Truth | [X] | 200 |
| Physical Truth | [X] | 300 |
| Control Truth | [X] | 200 |
| **Total** | **[X]** | **1000** |

**Minimum Required: 800**

### 6.3 Truth Monitoring

The system automatically monitors for:

- Deed transfers
- New liens
- Tax delinquencies
- Insurance lapses
- Appraisal expiration
- Ownership changes

Any adverse change triggers immediate TEV recalculation.

---

## SECTION 7: RISK DISCLOSURES

### 7.1 Token-Specific Risks

| Risk | Mitigation |
|------|------------|
| Smart contract risk | Audited contracts, formal verification |
| Oracle risk | Multi-oracle design, dispute mechanism |
| Blockchain risk | Multi-chain capability, emergency pause |
| Liquidity risk | Restricted transfers, no secondary market |

### 7.2 Real Estate Risks

| Risk | Mitigation |
|------|------------|
| Valuation risk | Multi-appraiser TEV, conservative LTV |
| Title risk | Title insurance, county oracle verification |
| Environmental risk | Phase I/II completed, ongoing monitoring |
| Tenant risk | Rent roll verification, insurance |

### 7.3 Regulatory Risks

| Risk | Mitigation |
|------|------------|
| Securities classification | Reg D compliance, restricted transfers |
| Banking regulations | UCC-8 structure, recognized collateral |
| Tax treatment | Tax opinion obtained |

---

## SECTION 8: EVENTS OF DEFAULT

### 8.1 Automatic Default Triggers

- LTV exceeds liquidation threshold
- Truth score drops below 800
- Property enters dispute status
- Deed transferred without consent
- Insurance lapses
- Material adverse change in property condition

### 8.2 Borrower Default Triggers

- Missed payment
- Covenant breach
- Bankruptcy filing
- Material misrepresentation

### 8.3 Remedies

Upon default:

1. **Accelerate loan** - Full balance due immediately
2. **Liquidate collateral** - Tokens transferred to lender
3. **Exercise property rights** - Lender gains control of LLC
4. **Pursue deficiency** - If collateral insufficient

---

## SECTION 9: DOCUMENTATION REQUIREMENTS

### 9.1 Closing Documents

- [ ] Loan Agreement
- [ ] Promissory Note
- [ ] Security Agreement (Tokens)
- [ ] Pledge Agreement
- [ ] UCC-1 Financing Statement
- [ ] Operating Agreement Amendment
- [ ] Title Insurance Policy
- [ ] Appraisal Report
- [ ] Environmental Report
- [ ] Insurance Certificates
- [ ] Legal Opinion (Token Structure)
- [ ] Legal Opinion (Security Interest)

### 9.2 Ongoing Reporting

| Report | Frequency |
|--------|-----------|
| TEV Certificate | Quarterly |
| Rent Roll | Monthly |
| Operating Statement | Quarterly |
| Insurance Certificate | Annually |
| Compliance Certificate | Quarterly |

---

## SECTION 10: SIGNATURES

### For Borrower:

**[LEGAL_ENTITY_NAME]**

By: _________________________ Date: _____________

Name: _________________________

Title: _________________________


### For Lender:

**[BANK_NAME]**

By: _________________________ Date: _____________

Name: _________________________

Title: _________________________

---

## APPENDIX A: SMART CONTRACT ADDRESSES

| Contract | Address | Network |
|----------|---------|---------|
| TruthEngine | 0x... | [Network] |
| TEVCalculator | 0x... | [Network] |
| FTHEnforcer | 0x... | [Network] |
| RWAToken | 0x... | [Network] |
| CountyRecorderOracle | 0x... | [Network] |
| ComplianceRegistry | 0x... | [Network] |

---

## APPENDIX B: AUDIT REPORTS

| Auditor | Date | Scope | Result |
|---------|------|-------|--------|
| [Firm 1] | [Date] | Smart Contracts | Pass |
| [Firm 2] | [Date] | Financial | Pass |
| [Firm 3] | [Date] | Compliance | Pass |

---

*This term sheet is for discussion purposes only and does not constitute a commitment to lend.*
