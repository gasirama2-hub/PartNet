;; PartNet Marketplace - Blockchain Spare Parts Trading Platform
;; A decentralized marketplace for spare parts with guaranteed authenticity

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u1001))
(define-constant ERR-PART-NOT-FOUND (err u1002))
(define-constant ERR-PART-ALREADY-EXISTS (err u1003))
(define-constant ERR-INSUFFICIENT-FUNDS (err u1004))
(define-constant ERR-PART-NOT-AVAILABLE (err u1005))
(define-constant ERR-INVALID-PRICE (err u1006))
(define-constant ERR-INVALID-RATING (err u1007))
(define-constant ERR-SELF-PURCHASE (err u1008))
(define-constant ERR-ALREADY-RATED (err u1009))
(define-constant ERR-NO-PURCHASE-HISTORY (err u1010))
(define-constant ERR-INVALID-CATEGORY (err u1011))
(define-constant ERR-PART-NAME-TOO-LONG (err u1012))
(define-constant ERR-DESCRIPTION-TOO-LONG (err u1013))

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-PART-NAME-LENGTH u100)
(define-constant MAX-DESCRIPTION-LENGTH u500)
(define-constant MAX-MANUFACTURER-LENGTH u100)
(define-constant MIN-PRICE u1)
(define-constant MAX-RATING u5)
(define-constant MIN-RATING u1)

;; Data variables
(define-data-var part-id-nonce uint u0)
(define-data-var total-parts-registered uint u0)
(define-data-var total-transactions uint u0)
(define-data-var marketplace-fee-percentage uint u2) ;; 2% fee

;; Part data structure
(define-map parts
  { part-id: uint }
  {
    name: (string-ascii 100),
    description: (string-ascii 500),
    category: (string-ascii 50),
    manufacturer: (string-ascii 100),
    model-year: uint,
    price: uint,
    seller: principal,
    is-available: bool,
    authenticity-verified: bool,
    date-registered: uint,
    compatibility-info: (string-ascii 200),
    condition: (string-ascii 20)
  }
)

;; User profile data structure
(define-map user-profiles
  { user: principal }
  {
    total-sales: uint,
    total-purchases: uint,
    reputation-score: uint,
    total-ratings: uint,
    is-verified-seller: bool,
    registration-date: uint
  }
)

;; Transaction history
(define-map transactions
  { transaction-id: uint }
  {
    part-id: uint,
    buyer: principal,
    seller: principal,
    price: uint,
    transaction-date: uint,
    is-completed: bool,
    buyer-rated: bool,
    seller-rated: bool
  }
)

;; Purchase history mapping
(define-map purchase-history
  { buyer: principal, part-id: uint }
  {
    transaction-id: uint,
    purchase-date: uint,
    price-paid: uint
  }
)

;; Seller parts mapping (for efficient lookups)
(define-map seller-parts
  { seller: principal, part-id: uint }
  { is-active: bool }
)

;; Category listings
(define-map category-parts
  { category: (string-ascii 50), part-id: uint }
  { is-listed: bool }
)

;; Authenticity certificates
(define-map authenticity-certificates
  { part-id: uint }
  {
    certificate-id: (string-ascii 100),
    issuer: principal,
    issue-date: uint,
    verification-details: (string-ascii 300),
    is-valid: bool
  }
)

;; Rating system
(define-map user-ratings
  { rater: principal, rated-user: principal, transaction-id: uint }
  {
    rating: uint,
    review: (string-ascii 200),
    rating-date: uint
  }
)

;; Private functions

;; Generate next part ID
(define-private (get-next-part-id)
  (let ((next-id (+ (var-get part-id-nonce) u1)))
    (var-set part-id-nonce next-id)
    next-id
  )
)

;; Validate part name length
(define-private (is-valid-part-name (name (string-ascii 100)))
  (and 
    (> (len name) u0)
    (<= (len name) MAX-PART-NAME-LENGTH)
  )
)

;; Validate description length
(define-private (is-valid-description (description (string-ascii 500)))
  (<= (len description) MAX-DESCRIPTION-LENGTH)
)

;; Validate price
(define-private (is-valid-price (price uint))
  (>= price MIN-PRICE)
)

;; Validate rating
(define-private (is-valid-rating (rating uint))
  (and 
    (>= rating MIN-RATING)
    (<= rating MAX-RATING)
  )
)

;; Calculate reputation score
(define-private (calculate-reputation-score (total-ratings uint) (current-score uint) (new-rating uint))
  (if (is-eq total-ratings u0)
    new-rating
    (/ (+ (* current-score total-ratings) new-rating) (+ total-ratings u1))
  )
)

;; Initialize user profile if not exists
(define-private (init-user-profile (user principal))
  (match (map-get? user-profiles { user: user })
    existing-profile true
    (map-set user-profiles
      { user: user }
      {
        total-sales: u0,
        total-purchases: u0,
        reputation-score: u0,
        total-ratings: u0,
        is-verified-seller: false,
        registration-date: stacks-block-height
      }
    )
  )
)

;; Public functions

;; Register a new spare part
(define-public (register-part 
  (name (string-ascii 100))
  (description (string-ascii 500))
  (category (string-ascii 50))
  (manufacturer (string-ascii 100))
  (model-year uint)
  (price uint)
  (compatibility-info (string-ascii 200))
  (condition (string-ascii 20))
)
  (let (
    (part-id (get-next-part-id))
    (seller tx-sender)
  )
    ;; Input validation
    (asserts! (is-valid-part-name name) ERR-PART-NAME-TOO-LONG)
    (asserts! (is-valid-description description) ERR-DESCRIPTION-TOO-LONG)
    (asserts! (is-valid-price price) ERR-INVALID-PRICE)
    
    ;; Initialize seller profile
    (init-user-profile seller)
    
    ;; Register the part
    (map-set parts
      { part-id: part-id }
      {
        name: name,
        description: description,
        category: category,
        manufacturer: manufacturer,
        model-year: model-year,
        price: price,
        seller: seller,
        is-available: true,
        authenticity-verified: false,
        date-registered: stacks-block-height,
        compatibility-info: compatibility-info,
        condition: condition
      }
    )
    
    ;; Add to seller parts mapping
    (map-set seller-parts
      { seller: seller, part-id: part-id }
      { is-active: true }
    )
    
    ;; Add to category mapping
    (map-set category-parts
      { category: category, part-id: part-id }
      { is-listed: true }
    )
    
    ;; Update counters
    (var-set total-parts-registered (+ (var-get total-parts-registered) u1))
    
    (ok part-id)
  )
)

;; Issue authenticity certificate
(define-public (issue-authenticity-certificate
  (part-id uint)
  (certificate-id (string-ascii 100))
  (verification-details (string-ascii 300))
)
  (let (
    (part-data (unwrap! (map-get? parts { part-id: part-id }) ERR-PART-NOT-FOUND))
  )
    ;; Only part owner can issue certificate initially
    (asserts! (is-eq tx-sender (get seller part-data)) ERR-NOT-AUTHORIZED)
    
    ;; Issue certificate
    (map-set authenticity-certificates
      { part-id: part-id }
      {
        certificate-id: certificate-id,
        issuer: tx-sender,
        issue-date: stacks-block-height,
        verification-details: verification-details,
        is-valid: true
      }
    )
    
    ;; Update part as verified
    (map-set parts
      { part-id: part-id }
      (merge part-data { authenticity-verified: true })
    )
    
    (ok true)
  )
)

;; Purchase a spare part
(define-public (purchase-part (part-id uint))
  (let (
    (part-data (unwrap! (map-get? parts { part-id: part-id }) ERR-PART-NOT-FOUND))
    (buyer tx-sender)
    (seller (get seller part-data))
    (price (get price part-data))
    (transaction-id (+ (var-get total-transactions) u1))
  )
    ;; Validation checks
    (asserts! (get is-available part-data) ERR-PART-NOT-AVAILABLE)
    (asserts! (not (is-eq buyer seller)) ERR-SELF-PURCHASE)
    
    ;; Initialize buyer profile
    (init-user-profile buyer)
    
    ;; Transfer payment (simplified - in real implementation would use STX transfer)
    ;; For demo purposes, we'll simulate the payment
    
    ;; Record transaction
    (map-set transactions
      { transaction-id: transaction-id }
      {
        part-id: part-id,
        buyer: buyer,
        seller: seller,
        price: price,
        transaction-date: stacks-block-height,
        is-completed: true,
        buyer-rated: false,
        seller-rated: false
      }
    )
    
    ;; Update purchase history
    (map-set purchase-history
      { buyer: buyer, part-id: part-id }
      {
        transaction-id: transaction-id,
        purchase-date: stacks-block-height,
        price-paid: price
      }
    )
    
    ;; Mark part as sold
    (map-set parts
      { part-id: part-id }
      (merge part-data { is-available: false })
    )
    
    ;; Update user profiles
    (let (
      (buyer-profile (default-to 
        { total-sales: u0, total-purchases: u0, reputation-score: u0, 
          total-ratings: u0, is-verified-seller: false, registration-date: stacks-block-height }
        (map-get? user-profiles { user: buyer })
      ))
      (seller-profile (default-to 
        { total-sales: u0, total-purchases: u0, reputation-score: u0, 
          total-ratings: u0, is-verified-seller: false, registration-date: stacks-block-height }
        (map-get? user-profiles { user: seller })
      ))
    )
      (map-set user-profiles
        { user: buyer }
        (merge buyer-profile { total-purchases: (+ (get total-purchases buyer-profile) u1) })
      )
      (map-set user-profiles
        { user: seller }
        (merge seller-profile { total-sales: (+ (get total-sales seller-profile) u1) })
      )
    )
    
    ;; Update total transactions
    (var-set total-transactions transaction-id)
    
    (ok transaction-id)
  )
)

;; Rate a user after transaction
(define-public (rate-user
  (transaction-id uint)
  (rated-user principal)
  (rating uint)
  (review (string-ascii 200))
)
  (let (
    (transaction-data (unwrap! (map-get? transactions { transaction-id: transaction-id }) ERR-NO-PURCHASE-HISTORY))
    (rater tx-sender)
  )
    ;; Validation
    (asserts! (is-valid-rating rating) ERR-INVALID-RATING)
    (asserts! (or 
      (and (is-eq rater (get buyer transaction-data)) (is-eq rated-user (get seller transaction-data)))
      (and (is-eq rater (get seller transaction-data)) (is-eq rated-user (get buyer transaction-data)))
    ) ERR-NOT-AUTHORIZED)
    
    ;; Check if already rated
    (asserts! (is-none (map-get? user-ratings { rater: rater, rated-user: rated-user, transaction-id: transaction-id }))
      ERR-ALREADY-RATED)
    
    ;; Add rating
    (map-set user-ratings
      { rater: rater, rated-user: rated-user, transaction-id: transaction-id }
      {
        rating: rating,
        review: review,
        rating-date: stacks-block-height
      }
    )
    
    ;; Update user reputation
    (let (
      (user-profile (default-to
        { total-sales: u0, total-purchases: u0, reputation-score: u0, 
          total-ratings: u0, is-verified-seller: false, registration-date: stacks-block-height }
        (map-get? user-profiles { user: rated-user })
      ))
      (current-score (get reputation-score user-profile))
      (total-ratings (get total-ratings user-profile))
      (new-score (calculate-reputation-score total-ratings current-score rating))
    )
      (map-set user-profiles
        { user: rated-user }
        (merge user-profile 
          { 
            reputation-score: new-score,
            total-ratings: (+ total-ratings u1)
          }
        )
      )
    )
    
    ;; Update transaction rating status
    (let (
      (updated-transaction (if (is-eq rater (get buyer transaction-data))
        (merge transaction-data { buyer-rated: true })
        (merge transaction-data { seller-rated: true })
      ))
    )
      (map-set transactions { transaction-id: transaction-id } updated-transaction)
    )
    
    (ok true)
  )
)

;; Update part price
(define-public (update-part-price (part-id uint) (new-price uint))
  (let (
    (part-data (unwrap! (map-get? parts { part-id: part-id }) ERR-PART-NOT-FOUND))
  )
    ;; Only seller can update price
    (asserts! (is-eq tx-sender (get seller part-data)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-price new-price) ERR-INVALID-PRICE)
    (asserts! (get is-available part-data) ERR-PART-NOT-AVAILABLE)
    
    (map-set parts
      { part-id: part-id }
      (merge part-data { price: new-price })
    )
    
    (ok true)
  )
)

;; Toggle part availability
(define-public (toggle-part-availability (part-id uint))
  (let (
    (part-data (unwrap! (map-get? parts { part-id: part-id }) ERR-PART-NOT-FOUND))
  )
    ;; Only seller can toggle availability
    (asserts! (is-eq tx-sender (get seller part-data)) ERR-NOT-AUTHORIZED)
    
    (map-set parts
      { part-id: part-id }
      (merge part-data { is-available: (not (get is-available part-data)) })
    )
    
    (ok (not (get is-available part-data)))
  )
)

;; Read-only functions

;; Get part details
(define-read-only (get-part-details (part-id uint))
  (map-get? parts { part-id: part-id })
)

;; Get user profile
(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles { user: user })
)

;; Get authenticity certificate
(define-read-only (get-authenticity-certificate (part-id uint))
  (map-get? authenticity-certificates { part-id: part-id })
)

;; Get transaction details
(define-read-only (get-transaction-details (transaction-id uint))
  (map-get? transactions { transaction-id: transaction-id })
)

;; Check if user purchased part
(define-read-only (has-purchased-part (buyer principal) (part-id uint))
  (is-some (map-get? purchase-history { buyer: buyer, part-id: part-id }))
)

;; Get marketplace stats
(define-read-only (get-marketplace-stats)
  {
    total-parts: (var-get total-parts-registered),
    total-transactions: (var-get total-transactions),
    fee-percentage: (var-get marketplace-fee-percentage)
  }
)

;; Get current part ID nonce
(define-read-only (get-current-part-id)
  (var-get part-id-nonce)
)

;; title: partnet-marketplace
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

