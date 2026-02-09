
## Overview

This smart contract implements a trustless payment escrow mechanism for ride-sharing services. When a passenger books a ride, payment is locked in the contract until the trip is completed. Once both parties confirm completion, funds are released to the driver. This eliminates payment disputes and ensures both riders and drivers are protected.

## Core Features

- **Secure Trip Booking**: Passengers can initiate rides by locking payment in escrow
- **Multi-Party Confirmation**: Both driver and passenger must confirm ride completion
- **Automated Payment Release**: Funds automatically transfer to drivers after confirmation
- **Dispute Resolution**: Platform admin can resolve conflicts and cancel problematic trips
- **Trip History Tracking**: Complete audit trail of all ride transactions
- **Flexible Cancellation**: Trips can be cancelled with automatic refunds under specific conditions
- **Driver Ratings**: Post-trip rating system to maintain service quality

## Contract Functions

### Public Functions

- `create-trip`: Passenger initiates a ride and locks payment
- `accept-trip`: Driver accepts the ride request
- `start-trip`: Driver marks the trip as in progress
- `complete-trip-driver`: Driver confirms trip completion
- `complete-trip-passenger`: Passenger confirms trip completion and releases payment
- `cancel-trip`: Cancel trip before it starts (refund to passenger)
- `dispute-trip`: Mark a trip as disputed for admin resolution
- `resolve-dispute`: Admin resolves disputed trips
- `rate-driver`: Passenger rates driver after trip completion

### Read-Only Functions

- `get-trip-details`: Retrieve complete trip information
- `get-user-trip-count`: Get total trips for a user
- `get-driver-stats`: View driver ratings and trip count
- `is-trip-active`: Check if a trip is currently active

## Trip States

1. **pending**: Trip created, waiting for driver acceptance
2. **accepted**: Driver has accepted the trip
3. **in-progress**: Trip is actively happening
4. **completed**: Both parties confirmed, payment released
5. **cancelled**: Trip was cancelled before completion
6. **disputed**: Trip flagged for resolution

## Security Features

- Payment locked until completion confirmation
- Role-based access control (passenger, driver, admin)
- State validation for all transitions
- Timeout mechanisms for abandoned trips
- Immutable trip records for transparency

## Setup

1. Install Clarinet CLI
2. Clone this repository
3. Run `clarinet check` to validate contracts
4. Run `clarinet test` to execute test suite

## Usage Example

```clarity
;; Passenger creates a trip with 100 STX payment
(contract-call? .ride-share-escrow create-trip u100 'SP2DRIVER...)

;; Driver accepts the trip
(contract-call? .ride-share-escrow accept-trip u1)

;; Driver starts the trip
(contract-call? .ride-share-escrow start-trip u1)

;; After arrival, driver confirms completion
(contract-call? .ride-share-escrow complete-trip-driver u1)

;; Passenger confirms and payment is released
(contract-call? .ride-share-escrow complete-trip-passenger u1 u5)
```

## Development

Built with:
- Clarity 2.0
- Clarinet CLI
- Stacks Blockchain

## License

MIT
