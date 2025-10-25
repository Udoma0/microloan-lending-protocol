# Microloan Lending Protocol

## Overview

A peer-to-peer decentralized finance (DeFi) platform providing microloans to unbanked users, leveraging Clarity smart contracts for secure loan issuance, repayment, and default management on the Stacks blockchain.

## Project Description

The Microloan Lending Protocol enables transparent, trustless lending operations for underserved populations. By utilizing blockchain technology, the platform provides:

- **Decentralized Loan Management**: Issue and track microloans with complete transparency
- **Credit Scoring System**: On-chain credit ratings based on repayment history
- **Default Protection**: Automated default tracking and collateral management
- **Financial Inclusion**: Accessible lending for unbanked individuals

## Smart Contracts

### 1. loan-vault.clar
Manages the core lending operations including:
- Loan issuance with customizable terms
- Repayment schedule tracking
- Default detection and management
- Transparent on-chain accounting
- Principal and interest calculations

### 2. credit-score-oracle.clar
Handles decentralized credit rating functionality:
- Calculates borrower creditworthiness
- Updates scores based on repayment behavior
- Tracks collateral performance
- Maintains historical credit records

## Features

- **Secure Loan Issuance**: Create loans with defined amounts, interest rates, and terms
- **Automated Repayments**: Track and process loan repayments with precision
- **Credit History**: Build on-chain credit profiles for borrowers
- **Default Management**: Systematic handling of loan defaults
- **Transparent Operations**: All transactions recorded on blockchain

## Technology Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest

## Getting Started

### Prerequisites
- Clarinet installed
- Node.js and npm

### Installation

```bash
# Clone the repository
git clone <repository-url>

# Navigate to project directory
cd microloan-lending-protocol

# Install dependencies
npm install
```

### Testing

```bash
# Run tests
npm test

# Check contract syntax
clarinet check
```

## Contract Architecture

The protocol uses two independent contracts working in tandem:
- **loan-vault**: Handles all financial transactions and loan lifecycle
- **credit-score-oracle**: Maintains credit scoring and borrower reputation

## Use Cases

1. **Microenterprise Financing**: Small business owners can access capital
2. **Emergency Loans**: Quick access to funds for unexpected expenses
3. **Agricultural Financing**: Farmers can obtain seasonal loans
4. **Education Loans**: Students can fund their education

## Security Considerations

- All contracts use Clarity's built-in security features
- No cross-contract calls to minimize attack surface
- Immutable loan terms once created
- Principal-based access controls

## License

MIT License

## Contributing

Contributions are welcome! Please feel free to submit pull requests.

## Contact

For questions or support, please open an issue in the repository.
