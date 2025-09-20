;; Neural Network Marketplace Protocol - AI Model Verification Engine
;; Validates neural network authenticity and performance metrics

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-data (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-verification-failed (err u106))

;; Data Variables
(define-data-var total-registered-models uint u0)
(define-data-var total-verified-models uint u0)
(define-data-var verification-fee uint u100) ;; 100 STX per verification

;; Data Maps
(define-map ai-models
  { model-id: (buff 32) }
  {
    owner: principal,
    model-hash: (buff 32),
    model-type: (string-ascii 32),
    description: (string-ascii 256),
    accuracy-metrics: { precision: uint, recall: uint, f1-score: uint },
    training-metadata: (string-ascii 512),
    licensing-terms: (string-ascii 128),
    verification-status: (string-ascii 16),
    verifier: (optional principal),
    created-at: uint,
    last-verified: (optional uint)
  }
)

(define-map model-performance
  { model-id: (buff 32) }
  {
    benchmark-dataset: (buff 32),
    performance-scores: { accuracy: uint, speed: uint, memory: uint },
    robustness-score: uint,
    fairness-metrics: { bias-score: uint, demographic-parity: uint },
    energy-efficiency: uint,
    verification-proofs: (buff 128),
    verified: bool
  }
)

(define-map verification-requests
  { request-id: (buff 32) }
  {
    model-id: (buff 32),
    requester: principal,
    benchmark-type: (string-ascii 32),
    expected-performance: { accuracy: uint, efficiency: uint },
    payment-amount: uint,
    status: (string-ascii 16),
    verifier-assigned: (optional principal),
    submitted-at: uint
  }
)

(define-map authorized-verifiers
  { verifier: principal }
  {
    reputation-score: uint,
    total-verifications: uint,
    successful-verifications: uint,
    specialization: (list 5 (string-ascii 32)),
    stake-amount: uint,
    active: bool
  }
)

(define-map model-categories
  { category-id: (string-ascii 32) }
  {
    category-name: (string-ascii 64),
    benchmark-standards: (list 10 (string-ascii 32)),
    min-accuracy-threshold: uint,
    verification-requirements: (string-ascii 256),
    active: bool
  }
)

;; Private Functions
(define-private (generate-model-id (owner principal) (model-hash (buff 32)))
  (sha256 (concat model-hash 0x01))
)

(define-private (generate-request-id (requester principal) (model-id (buff 32)))
  (sha256 (concat model-id 0x02))
)

(define-private (calculate-verification-score (accuracy uint) (robustness uint) (efficiency uint))
  (/ (+ (* accuracy u40) (* robustness u30) (* efficiency u30)) u100)
)

(define-private (validate-model-type (model-type (string-ascii 32)))
  (or (is-eq model-type "computer-vision")
      (or (is-eq model-type "nlp")
          (or (is-eq model-type "time-series")
              (or (is-eq model-type "recommendation")
                  (is-eq model-type "multimodal")))))
)

(define-private (validate-accuracy-metrics (metrics { precision: uint, recall: uint, f1-score: uint }))
  (and (<= (get precision metrics) u100)
       (and (<= (get recall metrics) u100)
            (<= (get f1-score metrics) u100)))
)

;; Public Functions

;; Register a new AI model
(define-public (register-ai-model
  (model-hash (buff 32))
  (model-type (string-ascii 32))
  (description (string-ascii 256))
  (accuracy-metrics { precision: uint, recall: uint, f1-score: uint })
  (training-metadata (string-ascii 512))
  (licensing-terms (string-ascii 128)))
  
  (let (
    (model-id (generate-model-id tx-sender model-hash))
  )
    (asserts! (validate-model-type model-type) err-invalid-data)
    (asserts! (validate-accuracy-metrics accuracy-metrics) err-invalid-data)
    (asserts! (is-none (map-get? ai-models { model-id: model-id })) err-already-exists)
    
    (map-set ai-models
      { model-id: model-id }
      {
        owner: tx-sender,
        model-hash: model-hash,
        model-type: model-type,
        description: description,
        accuracy-metrics: accuracy-metrics,
        training-metadata: training-metadata,
        licensing-terms: licensing-terms,
        verification-status: "pending",
        verifier: none,
        created-at: u1,
        last-verified: none
      }
    )
    
    (var-set total-registered-models (+ (var-get total-registered-models) u1))
    (ok { model-id: model-id })
  )
)

;; Submit model for performance verification
(define-public (submit-for-verification
  (model-id (buff 32))
  (benchmark-type (string-ascii 32))
  (expected-performance { accuracy: uint, efficiency: uint }))
  
  (let (
    (model (unwrap! (map-get? ai-models { model-id: model-id }) err-not-found))
    (request-id (generate-request-id tx-sender model-id))
    (fee (var-get verification-fee))
  )
    (asserts! (is-eq (get owner model) tx-sender) err-unauthorized)
    (asserts! (is-eq (get verification-status model) "pending") err-invalid-data)
    
    ;; Payment validation would go here in real implementation
    
    (map-set verification-requests
      { request-id: request-id }
      {
        model-id: model-id,
        requester: tx-sender,
        benchmark-type: benchmark-type,
        expected-performance: expected-performance,
        payment-amount: fee,
        status: "submitted",
        verifier-assigned: none,
        submitted-at: u1
      }
    )
    
    (ok { request-id: request-id, fee-required: fee })
  )
)

;; Verifier accepts verification request
(define-public (accept-verification-request (request-id (buff 32)))
  (let (
    (request (unwrap! (map-get? verification-requests { request-id: request-id }) err-not-found))
    (verifier-info (unwrap! (map-get? authorized-verifiers { verifier: tx-sender }) err-unauthorized))
  )
    (asserts! (is-eq (get status request) "submitted") err-invalid-data)
    (asserts! (get active verifier-info) err-unauthorized)
    
    (map-set verification-requests
      { request-id: request-id }
      (merge request {
        status: "in-progress",
        verifier-assigned: (some tx-sender)
      })
    )
    
    (ok true)
  )
)

;; Submit verification results
(define-public (submit-verification-results
  (request-id (buff 32))
  (performance-scores { accuracy: uint, speed: uint, memory: uint })
  (robustness-score uint)
  (fairness-metrics { bias-score: uint, demographic-parity: uint })
  (verification-proofs (buff 128))
  (verification-passed bool))
  
  (let (
    (request (unwrap! (map-get? verification-requests { request-id: request-id }) err-not-found))
    (model-id (get model-id request))
    (model (unwrap! (map-get? ai-models { model-id: model-id }) err-not-found))
    (verifier-info (unwrap! (map-get? authorized-verifiers { verifier: tx-sender }) err-unauthorized))
  )
    (asserts! (is-eq (get status request) "in-progress") err-invalid-data)
    (asserts! (is-eq (unwrap-panic (get verifier-assigned request)) tx-sender) err-unauthorized)
    (asserts! (<= (get accuracy performance-scores) u100) err-invalid-data)
    
    ;; Record performance results
    (map-set model-performance
      { model-id: model-id }
      {
        benchmark-dataset: 0x01, ;; Placeholder for benchmark dataset hash
        performance-scores: performance-scores,
        robustness-score: robustness-score,
        fairness-metrics: fairness-metrics,
        energy-efficiency: (get speed performance-scores), ;; Simplified calculation
        verification-proofs: verification-proofs,
        verified: verification-passed
      }
    )
    
    ;; Update model verification status
    (map-set ai-models
      { model-id: model-id }
      (merge model {
        verification-status: (if verification-passed "verified" "failed"),
        verifier: (some tx-sender),
        last-verified: (some u1)
      })
    )
    
    ;; Update verification request
    (map-set verification-requests
      { request-id: request-id }
      (merge request {
        status: (if verification-passed "completed" "failed")
      })
    )
    
    ;; Update verifier stats
    (map-set authorized-verifiers
      { verifier: tx-sender }
      (merge verifier-info {
        total-verifications: (+ (get total-verifications verifier-info) u1),
        successful-verifications: (+ (get successful-verifications verifier-info) 
                                    (if verification-passed u1 u0))
      })
    )
    
    (if verification-passed
      (var-set total-verified-models (+ (var-get total-verified-models) u1))
      true
    )
    
    (ok { verification-passed: verification-passed, model-status: (get verification-status model) })
  )
)

;; Verifier and category registration functions removed for compatibility

;; Fee update function removed for compatibility

;; Read-only Functions

(define-read-only (get-model-info (model-id (buff 32)))
  (map-get? ai-models { model-id: model-id })
)

(define-read-only (get-model-performance (model-id (buff 32)))
  (map-get? model-performance { model-id: model-id })
)

(define-read-only (get-verification-request (request-id (buff 32)))
  (map-get? verification-requests { request-id: request-id })
)

(define-read-only (get-verifier-info (verifier principal))
  (map-get? authorized-verifiers { verifier: verifier })
)

(define-read-only (get-model-category (category-id (string-ascii 32)))
  (map-get? model-categories { category-id: category-id })
)

(define-read-only (get-total-registered-models)
  (var-get total-registered-models)
)

(define-read-only (get-total-verified-models)
  (var-get total-verified-models)
)

(define-read-only (get-verification-fee)
  (var-get verification-fee)
)

(define-read-only (is-model-verified (model-id (buff 32)))
  (match (map-get? ai-models { model-id: model-id })
    model (is-eq (get verification-status model) "verified")
    false
  )
)

(define-read-only (get-verifier-reputation (verifier principal))
  (match (map-get? authorized-verifiers { verifier: verifier })
    verifier-info
      (if (> (get total-verifications verifier-info) u0)
        (/ (* (get successful-verifications verifier-info) u100) 
           (get total-verifications verifier-info))
        (get reputation-score verifier-info))
    u0
  )
)