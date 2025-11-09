# 🏘️ Neighborhood Watch DAO

A decentralized autonomous organization for community security where residents submit security alerts and fund local interventions through democratic proposals and voting.

## 🌟 Features

- 🚨 **Security Alert System**: Report neighborhood security incidents
- 📝 **Proposal Creation**: Create funding proposals for security interventions
- 🗳️ **Democratic Voting**: Members vote on proposals
- 💰 **Community Funding**: Pool resources for security improvements
- 👥 **Member Management**: Join the DAO and build reputation
- 📊 **Transparent Governance**: All actions recorded on blockchain

## 🚀 Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for testing

### Installation

```bash
git clone <repository-url>
cd Neighborhood-Watch-DAO
clarinet integrate
```

## 📖 Usage

### 1. Join the DAO 👋
```clarity
(contract-call? .Neighborhood-Watch-DAO join-dao)
```

### 2. Submit Security Alert 🚨
```clarity
(contract-call? .Neighborhood-Watch-DAO submit-alert 
  "Main Street" 
  "Broken streetlight creating safety hazard" 
  u3)
```

### 3. Create Intervention Proposal 💡
```clarity
(contract-call? .Neighborhood-Watch-DAO create-proposal
  "Fix Broken Streetlight"
  "Replace broken streetlight on Main Street for safety"
  u1000000
  u1)
```

### 4. Vote on Proposals 🗳️
```clarity
(contract-call? .Neighborhood-Watch-DAO vote-proposal u1 true)
```

### 5. Contribute Funds 💰
```clarity
(contract-call? .Neighborhood-Watch-DAO contribute-funds u500000)
```

### 6. Execute Approved Proposals ✅
```clarity
(contract-call? .Neighborhood-Watch-DAO execute-proposal u1)
```

## 📊 Query Functions

- `get-alert`: Retrieve security alert details
- `get-proposal`: Get proposal information
- `get-member`: Check member status and reputation
- `get-contract-balance`: View DAO treasury balance
- `get-alert-count`: Total security alerts submitted
- `get-proposal-count`: Total proposals created
- `has-voted`: Check if member voted on proposal

## 🔧 Contract Parameters

- **Minimum Proposal Amount**: 1,000,000 microSTX
- **Voting Period**: 144 blocks (~24 hours)
- **Initial Member Reputation**: 10 points
- **Reputation Bonus**: 1 point per 100,000 microSTX contributed

## 🏛️ Governance

The DAO operates on simple majority voting where:
- Only members can submit alerts and create proposals
- Proposals require minimum funding threshold
- Voting period lasts 144 blocks
- Proposals execute automatically if votes-for > votes-against
- Each member gets one vote per proposal

## 🧪 Testing

```bash
clarinet test
```

## 🤝 Contributing

1. Fork the repository
2. Create feature branch
3. Submit pull request with tests

## 📄 License

MIT License - see LICENSE file for details

## 🔗 Links

- [Stacks Documentation](https://docs.stacks.co/)
- [Clarity Language Reference](https://clarity-lang.org/)
- [Clarinet Documentation](https://github.com/hirosystems/clarinet)
