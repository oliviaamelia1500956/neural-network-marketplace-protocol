;; Neural Network Marketplace Protocol - Collaborative AI Revenue Distributor
;; Automates revenue sharing for collaborative AI projects and licensing

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-data (err u203))
(define-constant err-insufficient-funds (err u204))
(define-constant err-unauthorized (err u205))

;; Data Variables
(define-data-var total-revenue-distributed uint u0)
(define-data-var platform-fee-rate uint u250) ;; 2.5% in basis points
(define-data-var total-collaborative-projects uint u0)

;; Data Maps
(define-map ai-model-licenses
  { license-id: (buff 32) }
  {
    model-id: (buff 32),
    licensee: principal,
    licensor: principal,
    license-type: (string-ascii 32),
    usage-rights: (string-ascii 128),
    payment-amount: uint,
    revenue-share-rate: uint,
    duration: uint,
    active: bool,
    created-at: uint
  }
)

(define-map revenue-pools
  { pool-id: (buff 32) }
  {
    model-id: (buff 32),
    total-revenue: uint,
    distributed-amount: uint,
    contributor-count: uint,
    pool-status: (string-ascii 16),
    created-at: uint,
    last-distribution: (optional uint)
  }
)

(define-map contributor-shares
  { pool-id: (buff 32), contributor: principal }
  {
    contribution-type: (string-ascii 32),
    share-percentage: uint,
    total-earned: uint,
    last-payout: (optional uint),
    contribution-details: (string-ascii 256)
  }
)

(define-map model-sales
  { sale-id: (buff 32) }
  {
    model-id: (buff 32),
    buyer: principal,
    seller: principal,
    sale-price: uint,
    platform-fees: uint,
    seller-revenue: uint,
    sale-type: (string-ascii 16),
    timestamp: uint
  }
)

(define-map usage-tracking
  { model-id: (buff 32), user: principal }
  {
    total-usage-count: uint,
    last-usage: uint,
    usage-fees-paid: uint,
    license-id: (optional (buff 32))
  }
)

;; Private Functions
(define-private (generate-license-id (model-id (buff 32)) (licensee principal))
  (sha256 (concat model-id 0x01))
)

(define-private (generate-pool-id (model-id (buff 32)))
  (sha256 (concat model-id 0x02))
)

(define-private (generate-sale-id (model-id (buff 32)) (buyer principal))
  (sha256 (concat model-id 0x03))
)

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-rate)) u10000)
)

(define-private (calculate-seller-revenue (sale-price uint))
  (let (
    (platform-fee (calculate-platform-fee sale-price))
  )
    (- sale-price platform-fee)
  )
)

(define-private (validate-license-type (license-type (string-ascii 32)))
  (or (is-eq license-type "commercial")
      (or (is-eq license-type "research")
          (or (is-eq license-type "educational")
              (is-eq license-type "open-source"))))
)

;; Public Functions

;; Create AI model license
(define-public (create-model-license
  (model-id (buff 32))
  (licensee principal)
  (license-type (string-ascii 32))
  (usage-rights (string-ascii 128))
  (payment-amount uint)
  (revenue-share-rate uint)
  (duration uint))
  
  (let (
    (license-id (generate-license-id model-id licensee))
  )
    (asserts! (validate-license-type license-type) err-invalid-data)
    (asserts! (<= revenue-share-rate u100) err-invalid-data)
    (asserts! (> payment-amount u0) err-invalid-data)
    (asserts! (is-none (map-get? ai-model-licenses { license-id: license-id })) err-already-exists)
    
    (map-set ai-model-licenses
      { license-id: license-id }
      {
        model-id: model-id,
        licensee: licensee,
        licensor: tx-sender,
        license-type: license-type,
        usage-rights: usage-rights,
        payment-amount: payment-amount,
        revenue-share-rate: revenue-share-rate,
        duration: duration,
        active: true,
        created-at: u1
      }
    )
    
    (ok { license-id: license-id })
  )
)

;; Process model sale and distribute revenue
(define-public (process-model-sale
  (model-id (buff 32))
  (buyer principal)
  (sale-price uint)
  (sale-type (string-ascii 16)))
  
  (let (
    (sale-id (generate-sale-id model-id buyer))
    (platform-fee (calculate-platform-fee sale-price))
    (seller-revenue (calculate-seller-revenue sale-price))
  )
    (asserts! (> sale-price u0) err-invalid-data)
    (asserts! (is-none (map-get? model-sales { sale-id: sale-id })) err-already-exists)
    
    ;; Record the sale
    (map-set model-sales
      { sale-id: sale-id }
      {
        model-id: model-id,
        buyer: buyer,
        seller: tx-sender,
        sale-price: sale-price,
        platform-fees: platform-fee,
        seller-revenue: seller-revenue,
        sale-type: sale-type,
        timestamp: u1
      }
    )
    
    ;; Check if there's a revenue pool for collaborative project
    (match (map-get? revenue-pools { pool-id: (generate-pool-id model-id) })
      pool (begin
        ;; Update revenue pool
        (map-set revenue-pools
          { pool-id: (generate-pool-id model-id) }
          (merge pool {
            total-revenue: (+ (get total-revenue pool) seller-revenue)
          })
        )
        ;; TODO: Trigger revenue distribution
        true
      )
      ;; No revenue pool, seller gets full amount
      true
    )
    
    (var-set total-revenue-distributed (+ (var-get total-revenue-distributed) seller-revenue))
    (ok { sale-id: sale-id, seller-revenue: seller-revenue, platform-fee: platform-fee })
  )
)

;; Create revenue pool for collaborative project
(define-public (create-revenue-pool (model-id (buff 32)))
  (let (
    (pool-id (generate-pool-id model-id))
  )
    (asserts! (is-none (map-get? revenue-pools { pool-id: pool-id })) err-already-exists)
    
    (map-set revenue-pools
      { pool-id: pool-id }
      {
        model-id: model-id,
        total-revenue: u0,
        distributed-amount: u0,
        contributor-count: u0,
        pool-status: "active",
        created-at: u1,
        last-distribution: none
      }
    )
    
    (var-set total-collaborative-projects (+ (var-get total-collaborative-projects) u1))
    (ok { pool-id: pool-id })
  )
)

;; Add contributor to revenue pool
(define-public (add-contributor-to-pool
  (pool-id (buff 32))
  (contributor principal)
  (contribution-type (string-ascii 32))
  (share-percentage uint)
  (contribution-details (string-ascii 256)))
  
  (let (
    (pool (unwrap! (map-get? revenue-pools { pool-id: pool-id }) err-not-found))
  )
    (asserts! (is-eq (get pool-status pool) "active") err-invalid-data)
    (asserts! (<= share-percentage u100) err-invalid-data)
    (asserts! (is-none (map-get? contributor-shares { pool-id: pool-id, contributor: contributor })) err-already-exists)
    
    (map-set contributor-shares
      { pool-id: pool-id, contributor: contributor }
      {
        contribution-type: contribution-type,
        share-percentage: share-percentage,
        total-earned: u0,
        last-payout: none,
        contribution-details: contribution-details
      }
    )
    
    (map-set revenue-pools
      { pool-id: pool-id }
      (merge pool {
        contributor-count: (+ (get contributor-count pool) u1)
      })
    )
    
    (ok true)
  )
)

;; Distribute revenue to contributors
(define-public (distribute-pool-revenue (pool-id (buff 32)))
  (let (
    (pool (unwrap! (map-get? revenue-pools { pool-id: pool-id }) err-not-found))
    (undistributed-amount (- (get total-revenue pool) (get distributed-amount pool)))
  )
    (asserts! (> undistributed-amount u0) err-invalid-data)
    (asserts! (is-eq (get pool-status pool) "active") err-invalid-data)
    
    ;; In a full implementation, this would iterate through all contributors
    ;; and distribute based on their share percentages
    
    (map-set revenue-pools
      { pool-id: pool-id }
      (merge pool {
        distributed-amount: (get total-revenue pool),
        last-distribution: (some u1)
      })
    )
    
    (ok { distributed-amount: undistributed-amount })
  )
)

;; Record model usage for licensing fees
(define-public (record-model-usage
  (model-id (buff 32))
  (usage-fee uint)
  (license-id (optional (buff 32))))
  
  (let (
    (current-usage (default-to 
                     { total-usage-count: u0, last-usage: u0, usage-fees-paid: u0, license-id: none }
                     (map-get? usage-tracking { model-id: model-id, user: tx-sender })))
  )
    (asserts! (> usage-fee u0) err-invalid-data)
    
    (map-set usage-tracking
      { model-id: model-id, user: tx-sender }
      {
        total-usage-count: (+ (get total-usage-count current-usage) u1),
        last-usage: u1,
        usage-fees-paid: (+ (get usage-fees-paid current-usage) usage-fee),
        license-id: license-id
      }
    )
    
    ;; Add usage fee to revenue pool if exists
    (match (map-get? revenue-pools { pool-id: (generate-pool-id model-id) })
      pool (map-set revenue-pools
             { pool-id: (generate-pool-id model-id) }
             (merge pool {
               total-revenue: (+ (get total-revenue pool) usage-fee)
             }))
      true
    )
    
    (ok true)
  )
)

;; Platform fee rate update function removed for compatibility

;; Read-only Functions

(define-read-only (get-model-license (license-id (buff 32)))
  (map-get? ai-model-licenses { license-id: license-id })
)

(define-read-only (get-revenue-pool (pool-id (buff 32)))
  (map-get? revenue-pools { pool-id: pool-id })
)

(define-read-only (get-contributor-share (pool-id (buff 32)) (contributor principal))
  (map-get? contributor-shares { pool-id: pool-id, contributor: contributor })
)

(define-read-only (get-model-sale (sale-id (buff 32)))
  (map-get? model-sales { sale-id: sale-id })
)

(define-read-only (get-usage-tracking (model-id (buff 32)) (user principal))
  (map-get? usage-tracking { model-id: model-id, user: user })
)

(define-read-only (get-total-revenue-distributed)
  (var-get total-revenue-distributed)
)

(define-read-only (get-platform-fee-rate)
  (var-get platform-fee-rate)
)

(define-read-only (get-total-collaborative-projects)
  (var-get total-collaborative-projects)
)

(define-read-only (calculate-license-cost 
  (base-price uint) 
  (license-type (string-ascii 32)))
  
  (if (is-eq license-type "commercial")
    (* base-price u2) ;; 2x for commercial use
    (if (is-eq license-type "research")
      (/ (* base-price u5) u10) ;; 0.5x for research
      (if (is-eq license-type "educational")
        (/ (* base-price u2) u10) ;; 0.2x for educational
        base-price ;; 1x for open-source
      )
    )
  )
)