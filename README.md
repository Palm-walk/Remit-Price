# RemitPrice - Cross-border Remittance Settlement Pricing

## Overview

RemitPrice is a comprehensive smart contract built on the Stacks blockchain using Clarity for managing cross-border remittance settlements. The contract provides enterprise-grade features including dynamic pricing, KYC verification, agent management, promotional campaigns, and compliance controls.

## Features

### Core Functionality

- **Exchange Rate Management**: Support for multiple currency corridors with bid/ask spreads
- **Dynamic Fee Structure**: Volume-based fee tiers that reward high-volume users
- **Remittance Processing**: Complete transaction tracking with reference numbers
- **Cost Calculation**: Transparent pricing with fee breakdown before transaction

### User Management

- **User Profiles**: Track user activity, limits, and transaction history
- **KYC Verification**: Built-in support for Know Your Customer compliance
- **Daily Limits**: Configurable spending limits with automatic reset
- **Volume Tracking**: Monitor total remittances and volume per user

### Agent/Partner System

- **Agent Registration**: Onboard remittance agents and partners
- **Commission Management**: Configurable commission rates per agent
- **Performance Tracking**: Monitor agent volumes and transaction counts
- **Country Assignment**: Specify which countries each agent serves

### Compliance & Security

- **Transaction Limits**: Minimum and maximum amounts per remittance
- **Corridor Controls**: Enable/disable specific currency pairs
- **Daily Volume Caps**: Prevent excessive activity on specific corridors
- **Cancellation Window**: 24-hour cancellation period for transactions

### Promotional Features

- **Promo Codes**: Time-limited discount campaigns
- **Usage Limits**: Maximum uses per promotional code
- **Auto-expiration**: Promotions expire automatically after specified blocks

## Contract Architecture

### Data Structures

#### Exchange Rates
```clarity
{
  from-country: (string-ascii 3),
  to-country: (string-ascii 3)
} -> {
  rate: uint,
  spread: uint,
  last-updated: uint,
  is-active: bool
}
```

#### User Profiles
```clarity
{
  user: principal
} -> {
  kyc-verified: bool,
  daily-limit: uint,
  daily-spent: uint,
  last-reset-day: uint,
  total-remittances: uint,
  total-volume: uint,
  registered-at: uint
}
```

#### Remittances
```clarity
{
  remittance-id: uint
} -> {
  sender: principal,
  recipient: principal,
  from-country: (string-ascii 3),
  to-country: (string-ascii 3),
  amount-sent: uint,
  amount-received: uint,
  fee-paid: uint,
  exchange-rate-used: uint,
  timestamp: uint,
  status: (string-ascii 20),
  agent: (optional principal),
  reference-number: (string-ascii 32)
}
```

## Public Functions

### Admin Functions

#### set-exchange-rate
```clarity
(set-exchange-rate (from (string-ascii 3)) (to (string-ascii 3)) (rate uint) (spread uint))
```
Updates the exchange rate and spread for a currency corridor. Only callable by contract owner.

**Parameters:**
- `from`: Source currency code (e.g., "USD")
- `to`: Destination currency code (e.g., "EUR")
- `rate`: Exchange rate (multiplied by 1,000,000 for precision)
- `spread`: Spread in basis points

#### set-platform-fee
```clarity
(set-platform-fee (new-fee uint))
```
Updates the platform fee percentage. Maximum 10%. Only callable by contract owner.

**Parameters:**
- `new-fee`: Fee in basis points (250 = 2.5%)

#### register-agent
```clarity
(register-agent (agent principal) (name (string-ascii 50)) (commission uint) (countries (list 10 (string-ascii 3))))
```
Registers a new remittance agent or partner.

**Parameters:**
- `agent`: Principal address of the agent
- `name`: Agent name
- `commission`: Commission rate in basis points
- `countries`: List of country codes the agent serves

#### create-promotion
```clarity
(create-promotion (code (string-ascii 20)) (discount uint) (valid-blocks uint) (max-uses uint))
```
Creates a promotional discount code.

**Parameters:**
- `code`: Promotional code string
- `discount`: Discount percentage (0-100)
- `valid-blocks`: Number of blocks until expiration
- `max-uses`: Maximum number of times code can be used

#### verify-kyc
```clarity
(verify-kyc (user principal))
```
Marks a user as KYC verified. Only callable by contract owner.

### User Functions

#### register-user
```clarity
(register-user (daily-limit uint))
```
Registers a new user with specified daily spending limit.

**Parameters:**
- `daily-limit`: Maximum daily spending amount in micro-STX

#### create-remittance
```clarity
(create-remittance (recipient principal) (from (string-ascii 3)) (to (string-ascii 3)) (amount uint) (reference (string-ascii 32)) (promo (optional (string-ascii 20))))
```
Creates a new remittance transaction.

**Parameters:**
- `recipient`: Principal address of the recipient
- `from`: Source currency code
- `to`: Destination currency code
- `amount`: Amount to send in micro-STX
- `reference`: Unique reference number for tracking
- `promo`: Optional promotional code

**Returns:** Remittance ID

#### cancel-remittance
```clarity
(cancel-remittance (id uint))
```
Cancels a remittance within 24 hours of creation.

**Parameters:**
- `id`: Remittance ID to cancel

## Read-Only Functions

#### get-exchange-rate
```clarity
(get-exchange-rate (from (string-ascii 3)) (to (string-ascii 3)))
```
Retrieves the current exchange rate for a currency pair.

#### calculate-remittance-cost
```clarity
(calculate-remittance-cost (amount uint) (from (string-ascii 3)) (to (string-ascii 3)) (user principal) (promo (optional (string-ascii 20))))
```
Calculates the total cost breakdown for a remittance before execution.

**Returns:**
```clarity
{
  amount-sent: uint,
  base-fee: uint,
  spread-cost: uint,
  total-cost: uint,
  amount-received: uint,
  exchange-rate: uint,
  effective-fee-rate: uint
}
```

#### get-remittance
```clarity
(get-remittance (id uint))
```
Retrieves details of a specific remittance.

#### get-user-profile
```clarity
(get-user-profile (user principal))
```
Retrieves a user's profile information.

#### get-total-stats
```clarity
(get-total-stats)
```
Returns platform-wide statistics including total volume, fees, and transaction count.

## Fee Structure

### Base Fees
- Default platform fee: 2.5% (250 basis points)
- Maximum platform fee: 10% (1000 basis points)

### Volume-Based Tiers
- Tier 1: 0-50M micro-STX volume → 2.5% fee
- Tier 2: 50M-100M micro-STX volume → 2.0% fee
- Tier 3: 100M+ micro-STX volume → 1.5% fee

### Additional Costs
- Spread cost: Applied per currency corridor
- Promotional discounts: Applied on top of tier-based fees

## Pre-configured Exchange Rates

The contract initializes with the following exchange rates:

- USD → EUR: 0.850000 (spread: 0.5%)
- USD → GBP: 0.730000 (spread: 0.5%)
- USD → NGN: 1,650.000000 (spread: 1.0%)
- EUR → USD: 1.176470 (spread: 0.5%)
- GBP → USD: 1.369863 (spread: 0.5%)

Note: Rates are stored as integers multiplied by 1,000,000 for precision.

## Error Codes

- `u100`: err-owner-only - Function restricted to contract owner
- `u101`: err-invalid-amount - Amount outside valid range
- `u102`: err-invalid-rate - Invalid exchange rate or fee
- `u103`: err-corridor-not-found - Currency corridor doesn't exist
- `u104`: err-insufficient-balance - Insufficient balance for transaction
- `u105`: err-agent-not-found - Agent does not exist
- `u106`: err-agent-not-active - Agent is inactive
- `u107`: err-remittance-not-found - Remittance ID not found
- `u108`: err-already-cancelled - Remittance already cancelled
- `u109`: err-cannot-cancel - Cancellation period expired
- `u110`: err-limit-exceeded - Daily limit exceeded
- `u111`: err-kyc-required - KYC verification required

## Usage Examples

### Register as a User
```clarity
(contract-call? .remit-price register-user u100000000) ;; 100 STX daily limit
```

### Calculate Remittance Cost
```clarity
(contract-call? .remit-price calculate-remittance-cost u10000000 "USD" "EUR" tx-sender none)
```

### Create a Remittance
```clarity
(contract-call? .remit-price create-remittance 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 "USD" "EUR" u10000000 "REF12345" (some "PROMO10"))
```

### Check Exchange Rate
```clarity
(contract-call? .remit-price get-exchange-rate "USD" "EUR")
```

## Deployment

### Prerequisites
- Clarinet CLI installed
- Stacks blockchain node access
- STX tokens for deployment

### Deploy Steps

1. Clone the repository
2. Navigate to the project directory
3. Run Clarinet check to verify the contract:
```bash
clarinet check
```

4. Deploy to testnet:
```bash
clarinet deploy --testnet
```

5. Deploy to mainnet:
```bash
clarinet deploy --mainnet
```

## Testing

Run the test suite using Clarinet:

```bash
clarinet test
```

## Security Considerations

- All admin functions are restricted to the contract owner
- Daily limits prevent excessive spending
- 24-hour cancellation window provides user protection
- KYC verification can be required for compliance
- Exchange rates must be manually updated by trusted owner
- No automatic price feeds - requires active management

## Future Enhancements

Potential improvements for future versions:
- Oracle integration for automatic exchange rate updates
- Multi-signature admin controls
- Graduated cancellation fees
- Automated daily limit resets
- Agent reputation system
- Batch remittance processing
- Cross-chain bridge integration

## License

This smart contract is provided as-is for educational and commercial use.

## Support

For questions, issues, or feature requests, please open an issue in the project repository.

## Version

Current Version: 1.0.0
Last Updated: November 2025