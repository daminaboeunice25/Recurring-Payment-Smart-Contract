# 💳 Recurring Payment Smart Contract

A comprehensive Clarity smart contract that enables subscription-based payments on the Stacks blockchain. Perfect for SaaS services, donations, memberships, and any recurring payment scenarios.

## 🚀 Features

- ✅ **Service Creation**: Providers can create subscription services with custom pricing
- 💰 **Flexible Subscriptions**: Users can subscribe with custom payment intervals
- 🔄 **Automatic Payments**: Process recurring payments when due
- ⏸️ **Cancel/Reactivate**: Full control over subscription lifecycle
- 📊 **Comprehensive Tracking**: Monitor all subscriptions and payments
- 🛡️ **Secure**: Built-in authorization and validation checks

## 📋 Contract Functions

### For Service Providers

#### `create-service`
Create a new subscription service
```clarity
(contract-call? .recurring-payment-smart create-service "Premium SaaS" u1000000)
```

#### `update-service-amount`
Update pricing for your service
```clarity
(contract-call? .recurring-payment-smart update-service-amount u1 u1500000)
```

#### `deactivate-service`
Temporarily disable your service
```clarity
(contract-call? .recurring-payment-smart deactivate-service u1)
```

### For Subscribers

#### `subscribe`
Subscribe to a service with custom interval (in blocks)
```clarity
(contract-call? .recurring-payment-smart subscribe u1 u1440)
```
*Note: ~1440 blocks ≈ 1 day on Stacks*

#### `cancel-subscription`
Cancel an active subscription
```clarity
(contract-call? .recurring-payment-smart cancel-subscription u1)
```

#### `reactivate-subscription`
Reactivate a cancelled subscription
```clarity
(contract-call? .recurring-payment-smart reactivate-subscription u1)
```

### For Payment Processing

#### `process-payment`
Process a due payment for any subscriber
```clarity
(contract-call? .recurring-payment-smart process-payment 'SP1ABC...XYZ u1)
```

### 📖 Read-Only Functions

#### `get-subscription`
Get subscription details
```clarity
(contract-call? .recurring-payment-smart get-subscription 'SP1ABC...XYZ u1)
```

#### `get-service`
Get service information
```clarity
(contract-call? .recurring-payment-smart get-service u1)
```

#### `is-payment-due`
Check if payment is due
```clarity
(contract-call? .recurring-payment-smart is-payment-due 'SP1ABC...XYZ u1)
```

#### `get-contract-stats`
Get overall contract statistics
```clarity
(contract-call? .recurring-payment-smart get-contract-stats)
```

## 🏗️ Setup & Deployment

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Stacks wallet with STX for testing

### Installation

```bash
clarinet new recurring-payment-project
cd recurring-payment-project
```

Copy the contract code to `contracts/recurring-payment-smart.clar`

### Testing

```bash
clarinet console
```

### Deployment

```bash
clarinet deploy --testnet
```

## 💡 Usage Examples

### Example 1: Monthly SaaS Subscription
```clarity
;; Provider creates service
(contract-call? .recurring-payment-smart create-service "Monthly Pro Plan" u5000000)

;; User subscribes (monthly = ~43200 blocks)
(contract-call? .recurring-payment-smart subscribe u1 u43200)

;; Process payment when due
(contract-call? .recurring-payment-smart process-payment 'SP1USER...ABC u1)
```

### Example 2: Weekly Donation
```clarity
;; Create donation service
(contract-call? .recurring-payment-smart create-service "Weekly Charity Donation" u100000)

;; Subscribe weekly (~10080 blocks)
(contract-call? .recurring-payment-smart subscribe u1 u10080)
```

## ⚠️ Important Notes

- **Block Intervals**: Payment intervals are in Stacks blocks (~10 minutes each)
- **STX Balance**: Ensure sufficient STX balance for payments
- **Payment Processing**: Anyone can trigger payment processing for due subscriptions
- **Service Management**: Only service providers can modify their services

## 🔧 Error Codes

| Code | Description |
|------|-------------|
| u100 | Unauthorized access |
| u101 | Subscription not found |
| u102 | Subscription inactive |
| u103 | Payment failed |
| u104 | Insufficient balance |
| u105 | Invalid amount |
| u106 | Invalid interval |
| u107 | Subscription already exists |
| u108 | Payment not due |

## 🤝 Contributing

Feel free to submit issues and enhancement requests!

## 📄 License

This project is open source and available under the [MIT License](LICENSE).
```

**Git Commit Message:**
```
feat: implement recurring payment smart contract with subscription management
