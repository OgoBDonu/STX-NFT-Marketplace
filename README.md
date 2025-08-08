# STX NFT Marketplace

A decentralized marketplace for trading NFTs on the Stacks (STX) blockchain, implemented in Clarity.

## Table of Contents

* [Overview](#overview)
* [Features](#features)
* [Smart Contract Architecture](#smart-contract-architecture)
* [Deployment](#deployment)
* [Usage](#usage)

  * [Listing an NFT](#listing-an-nft)
  * [Purchasing an NFT](#purchasing-an-nft)
  * [Making an Offer](#making-an-offer)
  * [Accepting an Offer](#accepting-an-offer)
  * [Canceling a Listing](#canceling-a-listing)
  * [Withdrawing an Expired Offer](#withdrawing-an-expired-offer)
  * [Updating the Platform Fee (Admin)](#updating-the-platform-fee-admin)
* [Read-Only Views](#read-only-views)
* [Error Codes](#error-codes)
* [Statistics](#statistics)
* [Contributing](#contributing)
* [License](#license)

## Overview

This Clarity smart contract implements a fully on-chain NFT marketplace. Users can list NFTs for sale, purchase listed NFTs, make and accept offers, cancel listings, and withdraw expired offers. The contract also tracks marketplace-wide and per-user statistics, and enforces a configurable platform fee.

## Features

* List NFTs for sale with a fixed price
* Purchase NFTs directly
* Make time-limited offers on listed NFTs
* Accept offers as a seller
* Cancel active listings
* Withdraw expired offers
* Configurable platform fee (basis points)
* Per-user statistics: total sales, volume, listings
* Global volume tracking

## Smart Contract Architecture

### Constants

* `CONTRACT_OWNER`: Deployer of the contract
* Error constants (e.g. `ERR_UNAUTHORIZED`, `ERR_NOT_FOUND`)

### Data Maps & Variables

* `listings` (map): stores active and historical listings
* `offers` (map): stores escrowed offers per listing and buyer
* `marketplace-stats` (map): per-user stats (sales, volume, listings)
* `platform-fee-rate` (data-var): fee in basis points (default 250 = 2.5%)
* `next-listing-id` (data-var): sequential ID for new listings
* `total-volume` (data-var): cumulative STX volume traded

### NFT Trait

Defines the `nft-trait` interface with two functions:

```clarity
(get-owner (uint) (response (optional principal) uint))
(transfer   (uint principal principal) (response bool uint))
```

## Deployment

1. Install Stacks tooling (e.g. `clarity-cli`, `blockstack-cli`).

2. Configure your local or testnet node.

3. Deploy the contract:

   ```bash
   clarity-cli deploy contract stx-nft-marketplace.clar --network testnet
   ```

4. Note the resulting contract address for calls.

## Usage

### Listing an NFT

```clarity
(define-public (list-nft (nft-contract <nft-trait>) (token-id uint) (price uint)) ...)
```

1. Caller must own the NFT.
2. Price must be > 0.
3. Returns `ok listing-id` on success.

### Purchasing an NFT

```clarity
(define-public (purchase-nft (listing-id uint)) ...)
```

1. Buyer pays the listed price.
2. STX is split: seller receives `price - fee`, contract owner receives `fee`.
3. Listing is marked inactive.

### Making an Offer

```clarity
(define-public (make-offer (listing-id uint) (amount uint) (expires-in uint)) ...)
```

1. Offer amount escrowed in contract.
2. `expires-in` specifies blocks until expiration.

### Accepting an Offer

```clarity
(define-public (accept-offer (listing-id uint) (buyer principal)) ...)
```

1. Only the seller can call.
2. Transfers STX from escrow to seller and fee to owner.

### Canceling a Listing

```clarity
(define-public (cancel-listing (listing-id uint)) ...)
```

Sellers can cancel their active listings at any time.

### Withdrawing an Expired Offer

```clarity
(define-public (withdraw-offer (listing-id uint)) ...)
```

Buyers retrieve funds after offer expiration.

### Updating the Platform Fee (Admin)

```clarity
(define-public (update-platform-fee (new-fee uint)) ...)
```

Only contract owner may update fee (max 1000 = 10%).

## Read-Only Views

* `get-listing (listing-id)`: fetch listing details
* `get-offer (listing-id, buyer)`: fetch offer details
* `get-user-stats (user)`: fetch stats for a given principal
* `get-platform-fee-rate`: current fee rate
* `get-total-volume`: cumulative volume
* `calculate-fees (price)`: preview fee and seller amount

## Error Codes

| Code                       | Condition                 |
| -------------------------- | ------------------------- |
| `ERR_UNAUTHORIZED`         | Caller lacks permission   |
| `ERR_NOT_FOUND`            | Listing or offer absent   |
| `ERR_ALREADY_LISTED`       | Double listing prevention |
| `ERR_INSUFFICIENT_PAYMENT` | STX transfer failed       |
| `ERR_INVALID_PRICE`        | Price or fee out of range |
| `ERR_SELF_PURCHASE`        | Buyer equals seller       |
| `ERR_NOT_OWNER`            | NFT ownership mismatch    |

## Statistics

* **Per-User**: total sales count, total volume traded, active listings count
* **Global**: cumulative STX volume via `total-volume`

## Contributing

Contributions, issues, and feature requests are welcome. Please fork the repository and submit a pull request.

## License

This project is licensed under the MIT License. Feel free to use, modify, and distribute.
