;; Fractional IP Ownership & Trading Protocol
;; A smart contract for fractionalizing intellectual property assets and enabling trading

;; Constants
(define-constant ERR_NOT_AUTHORIZED (err u1000))
(define-constant ERR_INVALID_AMOUNT (err u1001))
(define-constant ERR_INSUFFICIENT_BALANCE (err u1002))
(define-constant ERR_IP_NOT_FOUND (err u1003))
(define-constant ERR_ALREADY_EXISTS (err u1004))
(define-constant ERR_INVALID_PRICE (err u1005))
(define-constant ERR_LISTING_NOT_FOUND (err u1006))
(define-constant ERR_CANNOT_BUY_OWN_LISTING (err u1007))
(define-constant ERR_INVALID_PERCENTAGE (err u1008))
(define-constant ERR_TOTAL_SUPPLY_EXCEEDED (err u1009))

;; Contract owner
(define-constant CONTRACT_OWNER tx-sender)

;; Platform fee (2%)
(define-constant PLATFORM_FEE u200) ;; 200 basis points = 2%
(define-constant BASIS_POINTS u10000)

;; Data structures

;; IP Asset definition
(define-map ip-assets
  { ip-id: uint }
  {
    owner: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    ip-type: (string-ascii 20), ;; patent, trademark, copyright, etc.
    total-supply: uint,
    created-at: uint,
    metadata-uri: (optional (string-ascii 200))
  }
)

;; Fractional ownership tracking
(define-map fractional-balances
  { ip-id: uint, owner: principal }
  { balance: uint }
)

;; Trading listings
(define-map listings
  { listing-id: uint }
  {
    seller: principal,
    ip-id: uint,
    amount: uint,
    price-per-unit: uint,
    created-at: uint,
    active: bool
  }
)

;; Revenue distribution records
(define-map revenue-distributions
  { ip-id: uint, distribution-id: uint }
  {
    total-amount: uint,
    per-unit-amount: uint,
    created-at: uint,
    distributed: bool
  }
)

;; User claimed revenue tracking
(define-map revenue-claims
  { ip-id: uint, distribution-id: uint, claimer: principal }
  { claimed: bool, amount: uint }
)

;; Voting proposals for IP governance
(define-map proposals
  { proposal-id: uint }
  {
    ip-id: uint,
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    voting-end: uint,
    votes-for: uint,
    votes-against: uint,
    executed: bool
  }
)

;; User votes on proposals
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote: bool, weight: uint }
)

;; Counters
(define-data-var next-ip-id uint u1)
(define-data-var next-listing-id uint u1)
(define-data-var next-distribution-id uint u1)
(define-data-var next-proposal-id uint u1)

;; Manual block counter (increment this manually or with admin function)
(define-data-var current-block uint u1)

;; Platform revenue
(define-data-var platform-revenue uint u0)

;; Helper function to get current timestamp
(define-private (get-current-time)
  (var-get current-block)
)

;; Admin function to increment block counter (simulate block progression)
(define-public (increment-block)
  (begin
    (var-set current-block (+ (var-get current-block) u1))
    (ok (var-get current-block))
  )
)

;; Read-only functions

(define-read-only (get-ip-asset (ip-id uint))
  (map-get? ip-assets { ip-id: ip-id })
)

(define-read-only (get-fractional-balance (ip-id uint) (owner principal))
  (default-to u0 (get balance (map-get? fractional-balances { ip-id: ip-id, owner: owner })))
)

(define-read-only (get-listing (listing-id uint))
  (map-get? listings { listing-id: listing-id })
)

(define-read-only (get-ownership-percentage (ip-id uint) (owner principal))
  (match (map-get? ip-assets { ip-id: ip-id })
    ip-data (let ((balance (get-fractional-balance ip-id owner))
                  (total-supply (get total-supply ip-data)))
              (if (> total-supply u0)
                (/ (* balance u10000) total-supply)
                u0))
    u0)
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

(define-read-only (get-platform-revenue)
  (var-get platform-revenue)
)

(define-read-only (get-current-block)
  (var-get current-block)
)

;; Public functions

;; Create a new IP asset and fractionalize it
(define-public (create-ip-asset 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (ip-type (string-ascii 20))
  (total-supply uint)
  (metadata-uri (optional (string-ascii 200))))
  
  (let ((ip-id (var-get next-ip-id)))
    (asserts! (> total-supply u0) ERR_INVALID_AMOUNT)
    
    ;; Create the IP asset
    (map-set ip-assets
      { ip-id: ip-id }
      {
        owner: tx-sender,
        title: title,
        description: description,
        ip-type: ip-type,
        total-supply: total-supply,
        created-at: (get-current-time),
        metadata-uri: metadata-uri
      })
    
    ;; Assign all fractions to the creator initially
    (map-set fractional-balances
      { ip-id: ip-id, owner: tx-sender }
      { balance: total-supply })
    
    ;; Increment counter
    (var-set next-ip-id (+ ip-id u1))
    
    (ok ip-id)))

;; Transfer fractional ownership
(define-public (transfer-fractions (ip-id uint) (amount uint) (recipient principal))
  (let ((sender-balance (get-fractional-balance ip-id tx-sender)))
    (asserts! (>= sender-balance amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (is-some (get-ip-asset ip-id)) ERR_IP_NOT_FOUND)
    
    ;; Update sender balance
    (map-set fractional-balances
      { ip-id: ip-id, owner: tx-sender }
      { balance: (- sender-balance amount) })
    
    ;; Update recipient balance
    (let ((recipient-balance (get-fractional-balance ip-id recipient)))
      (map-set fractional-balances
        { ip-id: ip-id, owner: recipient }
        { balance: (+ recipient-balance amount) }))
    
    (ok true)))

;; Create a listing to sell fractions
(define-public (create-listing (ip-id uint) (amount uint) (price-per-unit uint))
  (let ((listing-id (var-get next-listing-id))
        (seller-balance (get-fractional-balance ip-id tx-sender)))
    
    (asserts! (is-some (get-ip-asset ip-id)) ERR_IP_NOT_FOUND)
    (asserts! (>= seller-balance amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> price-per-unit u0) ERR_INVALID_PRICE)
    
    ;; Create the listing
    (map-set listings
      { listing-id: listing-id }
      {
        seller: tx-sender,
        ip-id: ip-id,
        amount: amount,
        price-per-unit: price-per-unit,
        created-at: (get-current-time),
        active: true
      })
    
    (var-set next-listing-id (+ listing-id u1))
    (ok listing-id)))

;; Buy fractions from a listing
(define-public (buy-fractions (listing-id uint) (amount uint))
  (match (map-get? listings { listing-id: listing-id })
    listing-data
    (let ((total-cost (* amount (get price-per-unit listing-data)))
          (platform-fee-amount (/ (* total-cost PLATFORM_FEE) BASIS_POINTS))
          (seller-amount (- total-cost platform-fee-amount))
          (seller (get seller listing-data))
          (ip-id (get ip-id listing-data)))
      
      (asserts! (get active listing-data) ERR_LISTING_NOT_FOUND)
      (asserts! (not (is-eq tx-sender seller)) ERR_CANNOT_BUY_OWN_LISTING)
      (asserts! (<= amount (get amount listing-data)) ERR_INVALID_AMOUNT)
      (asserts! (> amount u0) ERR_INVALID_AMOUNT)
      
      ;; Transfer STX to seller
      (try! (stx-transfer? seller-amount tx-sender seller))
      
      ;; Transfer platform fee
      (try! (stx-transfer? platform-fee-amount tx-sender CONTRACT_OWNER))
      (var-set platform-revenue (+ (var-get platform-revenue) platform-fee-amount))
      
      ;; Transfer fractions
      (try! (transfer-fractions ip-id amount seller))
      
      ;; Update or remove listing
      (if (is-eq amount (get amount listing-data))
        (map-set listings { listing-id: listing-id }
          (merge listing-data { active: false }))
        (map-set listings { listing-id: listing-id }
          (merge listing-data { amount: (- (get amount listing-data) amount) })))
      
      (ok true))
    ERR_LISTING_NOT_FOUND))

;; Cancel a listing
(define-public (cancel-listing (listing-id uint))
  (match (map-get? listings { listing-id: listing-id })
    listing-data
    (begin
      (asserts! (is-eq tx-sender (get seller listing-data)) ERR_NOT_AUTHORIZED)
      (asserts! (get active listing-data) ERR_LISTING_NOT_FOUND)
      
      (map-set listings { listing-id: listing-id }
        (merge listing-data { active: false }))
      
      (ok true))
    ERR_LISTING_NOT_FOUND))

;; Distribute revenue to fraction holders
(define-public (distribute-revenue (ip-id uint))
  (match (map-get? ip-assets { ip-id: ip-id })
    ip-data
    (let ((distribution-id (var-get next-distribution-id))
          (total-supply (get total-supply ip-data))
          (contract-balance (stx-get-balance (as-contract tx-sender))))
      
      (asserts! (is-eq tx-sender (get owner ip-data)) ERR_NOT_AUTHORIZED)
      (asserts! (> contract-balance u0) ERR_INVALID_AMOUNT)
      
      (let ((per-unit-amount (/ contract-balance total-supply)))
        (map-set revenue-distributions
          { ip-id: ip-id, distribution-id: distribution-id }
          {
            total-amount: contract-balance,
            per-unit-amount: per-unit-amount,
            created-at: (get-current-time),
            distributed: false
          })
        
        (var-set next-distribution-id (+ distribution-id u1))
        (ok distribution-id)))
    ERR_IP_NOT_FOUND))

;; Claim distributed revenue
(define-public (claim-revenue (ip-id uint) (distribution-id uint))
  (match (map-get? revenue-distributions { ip-id: ip-id, distribution-id: distribution-id })
    dist-data
    (let ((user-balance (get-fractional-balance ip-id tx-sender))
          (claim-amount (* user-balance (get per-unit-amount dist-data)))
          (already-claimed (default-to false 
            (get claimed (map-get? revenue-claims { ip-id: ip-id, distribution-id: distribution-id, claimer: tx-sender })))))
      
      (asserts! (not already-claimed) ERR_NOT_AUTHORIZED)
      (asserts! (> user-balance u0) ERR_INSUFFICIENT_BALANCE)
      (asserts! (> claim-amount u0) ERR_INVALID_AMOUNT)
      
      ;; Transfer STX to claimer
      (try! (as-contract (stx-transfer? claim-amount tx-sender tx-sender)))
      
      ;; Record the claim
      (map-set revenue-claims
        { ip-id: ip-id, distribution-id: distribution-id, claimer: tx-sender }
        { claimed: true, amount: claim-amount })
      
      (ok claim-amount))
    ERR_IP_NOT_FOUND))

;; Create governance proposal
(define-public (create-proposal 
  (ip-id uint)
  (title (string-ascii 100))
  (description (string-ascii 500))
  (voting-duration uint))
  
  (let ((proposal-id (var-get next-proposal-id))
        (user-balance (get-fractional-balance ip-id tx-sender)))
    
    (asserts! (is-some (get-ip-asset ip-id)) ERR_IP_NOT_FOUND)
    (asserts! (> user-balance u0) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> voting-duration u0) ERR_INVALID_AMOUNT)
    
    (map-set proposals
      { proposal-id: proposal-id }
      {
        ip-id: ip-id,
        proposer: tx-sender,
        title: title,
        description: description,
        voting-end: (+ (get-current-time) voting-duration),
        votes-for: u0,
        votes-against: u0,
        executed: false
      })
    
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)))

;; Vote on proposal
(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal-data
    (let ((ip-id (get ip-id proposal-data))
          (voting-weight (get-fractional-balance ip-id tx-sender))
          (existing-vote (map-get? votes { proposal-id: proposal-id, voter: tx-sender })))
      
      (asserts! (> voting-weight u0) ERR_INSUFFICIENT_BALANCE)
      (asserts! (< (get-current-time) (get voting-end proposal-data)) ERR_NOT_AUTHORIZED)
      (asserts! (is-none existing-vote) ERR_ALREADY_EXISTS)
      
      ;; Record the vote
      (map-set votes
        { proposal-id: proposal-id, voter: tx-sender }
        { vote: vote-for, weight: voting-weight })
      
      ;; Update proposal vote counts
      (if vote-for
        (map-set proposals { proposal-id: proposal-id }
          (merge proposal-data { votes-for: (+ (get votes-for proposal-data) voting-weight) }))
        (map-set proposals { proposal-id: proposal-id }
          (merge proposal-data { votes-against: (+ (get votes-against proposal-data) voting-weight) })))
      
      (ok true))
    ERR_IP_NOT_FOUND))

;; Deposit revenue to contract (for IP owner)
(define-public (deposit-revenue (ip-id uint) (amount uint))
  (match (map-get? ip-assets { ip-id: ip-id })
    ip-data
    (begin
      (asserts! (is-eq tx-sender (get owner ip-data)) ERR_NOT_AUTHORIZED)
      (asserts! (> amount u0) ERR_INVALID_AMOUNT)
      
      (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
      (ok true))
    ERR_IP_NOT_FOUND))

;; Withdraw platform revenue (contract owner only)
(define-public (withdraw-platform-revenue (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (<= amount (var-get platform-revenue)) ERR_INSUFFICIENT_BALANCE)
    
    (try! (stx-transfer? amount tx-sender CONTRACT_OWNER))
    (var-set platform-revenue (- (var-get platform-revenue) amount))
    (ok true)))

;; Additional helper functions for testing and administration

;; Get revenue distribution info
(define-read-only (get-revenue-distribution (ip-id uint) (distribution-id uint))
  (map-get? revenue-distributions { ip-id: ip-id, distribution-id: distribution-id })
)

;; Check if user has claimed revenue
(define-read-only (get-revenue-claim-status (ip-id uint) (distribution-id uint) (claimer principal))
  (map-get? revenue-claims { ip-id: ip-id, distribution-id: distribution-id, claimer: claimer })
)

;; Get vote info
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)