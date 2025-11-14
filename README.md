
A decentralized peer-to-peer lending platform built on Stacks blockchain using Clarity smart contracts. This system allows lenders to offer loans with custom terms while borrowers can request funds by locking collateral on-chain.

## Overview

The Loan Marketplace enables trustless lending through smart contracts. Borrowers lock collateral exceeding the loan value, and lenders fund requests based on interest rates and repayment schedules. All loan terms, collateral management, and repayment tracking happen entirely on-chain without intermediaries.

## Key Features

- **Collateralized Lending**: Borrowers must lock collateral worth more than the loan amount
- **Flexible Terms**: Lenders set interest rates, loan duration, and collateralization ratios
- **Automated Enforcement**: Smart contract handles collateral release or liquidation
- **Direct P2P**: No middlemen—borrowers and lenders interact directly through the contract
- **Transparent Tracking**: All loan states, payments, and history recorded on-chain

## How It Works

### For Borrowers
1. Request a loan specifying amount needed and collateral to lock
2. Lock STX collateral in the contract (must exceed loan value)
3. Wait for a lender to fund the request
4. Repay principal plus interest before the deadline
5. Reclaim collateral upon full repayment

### For Lenders
1. Browse open loan requests
2. Fund a request by transferring STX to the contract
3. Earn interest when borrower repays on time
4. Claim collateral if borrower defaults after deadline

### Loan Lifecycle
- **Requested**: Borrower creates request and locks collateral
- **Active**: Lender funds the loan, borrower receives funds
- **Repaid**: Borrower pays back loan + interest, collateral returned
- **Defaulted**: Deadline passes without repayment, lender claims collateral

## Contract Functions

### Borrower Actions
- `request-loan`: Create new loan request with collateral
- `repay-loan`: Pay back principal and interest to close loan
- `cancel-request`: Cancel unfunded request and reclaim collateral

### Lender Actions
- `fund-loan`: Provide STX to fund an open loan request
- `claim-collateral`: Seize collateral from defaulted loan
- `withdraw-repayment`: Collect principal and interest after repayment

### Read-Only Queries
- `get-loan`: Fetch complete loan details by ID
- `get-loan-count`: Total number of loans created
- `calculate-total-due`: Compute principal + interest owed
- `is-loan-defaulted`: Check if loan passed deadline without repayment

## Security Considerations

- Collateral always locked before loan activation
- Only loan participants can execute sensitive actions
- Time-based default protection for lenders
- No external dependencies or cross-contract calls

## Technical Details

- **Language**: Clarity
- **Network**: Stacks Blockchain
- **Token**: STX (native token)
- **Testing**: Clarinet test framework

## Getting Started

```bash
# Check contract syntax
clarinet check

# Run test suite
clarinet test

# Open Clarinet console
clarinet console
```

## Project Structure

```
loan-marketplace/
├── contracts/
│   └── loan-marketplace.clar
├── tests/
├── settings/
├── docs/
├── Clarinet.toml
├── package.json
└── README.md
```

## License

MIT
