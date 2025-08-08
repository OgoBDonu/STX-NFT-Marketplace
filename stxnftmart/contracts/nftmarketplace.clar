;; STX NFT Marketplace
;; Decentralized marketplace for trading NFTs with STX

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_NOT_FOUND (err u301))
(define-constant ERR_ALREADY_LISTED (err u302))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u303))
(define-constant ERR_INVALID_PRICE (err u304))
(define-constant ERR_SELF_PURCHASE (err u305))
(define-constant ERR_NOT_OWNER (err u306))
(define-constant ERR_INVALID_INPUT (err u307))

;; NFT listing structure
(define-map listings uint {
    nft-contract: principal,
    token-id: uint,
    seller: principal,
    price: uint,
    active: bool,
    created-at: uint
})

;; Offers on NFTs
(define-map offers { listing-id: uint, buyer: principal } {
    amount: uint,
    expires-at: uint,
    active: bool
})

;; Marketplace statistics
(define-map marketplace-stats principal {
    total-sales: uint,
    total-volume: uint,
    total-listings: uint
})

;; Platform fee configuration
(define-data-var platform-fee-rate uint u250) ;; 2.5% in basis points
(define-data-var next-listing-id uint u1)
(define-data-var total-volume uint u0)

;; List an NFT for sale
(define-public (list-nft (nft-contract <nft-trait>) (token-id uint) (price uint))
    (let ((listing-id (var-get next-listing-id))
          (seller tx-sender)
          (contract-principal (contract-of nft-contract)))
        ;; Input validation
        (asserts! (> price u0) ERR_INVALID_PRICE)
        (asserts! (<= price u1000000000) ERR_INVALID_PRICE) ;; Max 1B STX
        (asserts! (<= token-id u4294967295) ERR_INVALID_INPUT) ;; Max uint32 for token-id
        
        ;; Create listing
        (map-set listings listing-id {
            nft-contract: contract-principal,
            token-id: token-id,
            seller: seller,
            price: price,
            active: true,
            created-at: stacks-block-height
        })
        
        ;; Update seller stats
        (let ((seller-stats (default-to { total-sales: u0, total-volume: u0, total-listings: u0 } 
                                       (map-get? marketplace-stats seller))))
            (map-set marketplace-stats seller 
                (merge seller-stats { total-listings: (+ (get total-listings seller-stats) u1) }))
        )
        
        (var-set next-listing-id (+ listing-id u1))
        (ok listing-id)
    )
)

;; Purchase an NFT
(define-public (purchase-nft (listing-id uint))
    (let ((listing (unwrap! (map-get? listings listing-id) ERR_NOT_FOUND))
          (buyer tx-sender)
          (price (get price listing))
          (seller (get seller listing))
          (platform-fee (/ (* price (var-get platform-fee-rate)) u10000))
          (seller-amount (- price platform-fee)))
        
        (asserts! (get active listing) ERR_NOT_FOUND)
        (asserts! (not (is-eq buyer seller)) ERR_SELF_PURCHASE)
        
        ;; Transfer payment
        (try! (stx-transfer? seller-amount buyer seller))
        (try! (stx-transfer? platform-fee buyer CONTRACT_OWNER))
        
        ;; Transfer NFT (simplified - would need actual NFT transfer)
        ;; (try! (contract-call? nft-contract transfer token-id seller buyer))
        
        ;; Update listing status
        (map-set listings listing-id (merge listing { active: false }))
        
        ;; Update statistics
        (let ((seller-stats (default-to { total-sales: u0, total-volume: u0, total-listings: u0 } 
                                       (map-get? marketplace-stats seller)))
              (buyer-stats (default-to { total-sales: u0, total-volume: u0, total-listings: u0 } 
                                      (map-get? marketplace-stats buyer))))
            (map-set marketplace-stats seller 
                (merge seller-stats { 
                    total-sales: (+ (get total-sales seller-stats) u1),
                    total-volume: (+ (get total-volume seller-stats) price)
                }))
            (map-set marketplace-stats buyer 
                (merge buyer-stats { 
                    total-volume: (+ (get total-volume buyer-stats) price)
                }))
        )
        
        (var-set total-volume (+ (var-get total-volume) price))
        (ok true)
    )
)

;; Make an offer on an NFT
(define-public (make-offer (listing-id uint) (amount uint) (expires-in uint))
    (let ((listing (unwrap! (map-get? listings listing-id) ERR_NOT_FOUND))
          (buyer tx-sender))
        
        ;; Input validation
        (asserts! (> amount u0) ERR_INVALID_PRICE)
        (asserts! (<= amount u1000000000) ERR_INVALID_PRICE) ;; Max 1B STX
        (asserts! (> expires-in u0) ERR_INVALID_INPUT)
        (asserts! (<= expires-in u144000) ERR_INVALID_INPUT) ;; Max ~1000 days
        
        (let ((expires-at (+ stacks-block-height expires-in)))
            (asserts! (get active listing) ERR_NOT_FOUND)
            (asserts! (not (is-eq buyer (get seller listing))) ERR_SELF_PURCHASE)
            
            ;; Escrow the offer amount
            (try! (stx-transfer? amount buyer (as-contract tx-sender)))
            
            ;; Create offer
            (map-set offers { listing-id: listing-id, buyer: buyer } {
                amount: amount,
                expires-at: expires-at,
                active: true
            })
            
            (ok true)
        )
    )
)

;; Accept an offer
(define-public (accept-offer (listing-id uint) (buyer principal))
    (let ((listing (unwrap! (map-get? listings listing-id) ERR_NOT_FOUND))
          (seller tx-sender)
          (amount-key { listing-id: listing-id, buyer: buyer }))
        
        ;; Input validation
        (asserts! (> listing-id u0) ERR_INVALID_INPUT)
        (asserts! (<= listing-id (var-get next-listing-id)) ERR_INVALID_INPUT)
        
        (let ((offer (unwrap! (map-get? offers amount-key) ERR_NOT_FOUND))
              (amount (get amount offer))
              (platform-fee (/ (* amount (var-get platform-fee-rate)) u10000))
              (seller-amount (- amount platform-fee)))
            
            (asserts! (is-eq seller (get seller listing)) ERR_UNAUTHORIZED)
            (asserts! (get active listing) ERR_NOT_FOUND)
            (asserts! (get active offer) ERR_NOT_FOUND)
            (asserts! (<= stacks-block-height (get expires-at offer)) ERR_NOT_FOUND)
            
            ;; Transfer payment from escrow
            (try! (as-contract (stx-transfer? seller-amount tx-sender seller)))
            (try! (as-contract (stx-transfer? platform-fee tx-sender CONTRACT_OWNER)))
            
            ;; Update listing and offer status
            (map-set listings listing-id (merge listing { active: false }))
            (map-set offers amount-key (merge offer { active: false }))
            
            ;; Update statistics
            (var-set total-volume (+ (var-get total-volume) amount))
            
            (ok true)
        )
    )
)

;; Cancel listing
(define-public (cancel-listing (listing-id uint))
    (let ((listing (unwrap! (map-get? listings listing-id) ERR_NOT_FOUND)))
        (asserts! (is-eq tx-sender (get seller listing)) ERR_UNAUTHORIZED)
        (asserts! (get active listing) ERR_NOT_FOUND)
        
        (map-set listings listing-id (merge listing { active: false }))
        (ok true)
    )
)

;; Withdraw expired offer
(define-public (withdraw-offer (listing-id uint))
    (let ((offer-key { listing-id: listing-id, buyer: tx-sender }))
        ;; Input validation
        (asserts! (> listing-id u0) ERR_INVALID_INPUT)
        (asserts! (<= listing-id (var-get next-listing-id)) ERR_INVALID_INPUT)
        
        (let ((offer (unwrap! (map-get? offers offer-key) ERR_NOT_FOUND)))
            (asserts! (get active offer) ERR_NOT_FOUND)
            (asserts! (> stacks-block-height (get expires-at offer)) ERR_UNAUTHORIZED)
            
            ;; Return escrowed amount
            (try! (as-contract (stx-transfer? (get amount offer) tx-sender tx-sender)))
            
            (map-set offers offer-key (merge offer { active: false }))
            (ok (get amount offer))
        )
    )
)

;; Update platform fee (admin only)
(define-public (update-platform-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (<= new-fee u1000) ERR_INVALID_PRICE) ;; Max 10%
        (var-set platform-fee-rate new-fee)
        (ok new-fee)
    )
)

;; Read-only functions
(define-read-only (get-listing (listing-id uint))
    (map-get? listings listing-id)
)

(define-read-only (get-offer (listing-id uint) (buyer principal))
    (map-get? offers { listing-id: listing-id, buyer: buyer })
)

(define-read-only (get-user-stats (user principal))
    (map-get? marketplace-stats user)
)

(define-read-only (get-platform-fee-rate)
    (var-get platform-fee-rate)
)

(define-read-only (get-total-volume)
    (var-get total-volume)
)

(define-read-only (calculate-fees (price uint))
    (let ((platform-fee (/ (* price (var-get platform-fee-rate)) u10000)))
        {
            platform-fee: platform-fee,
            seller-amount: (- price platform-fee)
        }
    )
)

;; NFT trait definition
(define-trait nft-trait
    (
        (get-owner (uint) (response (optional principal) uint))
        (transfer (uint principal principal) (response bool uint))
    )
)
