(define-constant ERR_ESCROW_NOT_FOUND (err u200))
(define-constant ERR_DISPUTE_WINDOW_CLOSED (err u201))
(define-constant ERR_UNAUTHORIZED_RELEASE (err u202))
(define-constant ERR_INSUFFICIENT_ESCROW_BALANCE (err u203))
(define-constant ERR_DISPUTE_ALREADY_FILED (err u204))

(define-constant DISPUTE_WINDOW_BLOCKS u1440)
(define-constant PLATFORM_FEE_BASIS_POINTS u50)

(define-map payment-escrow
  { subscriber: principal, service-id: uint, payment-id: uint }
  {
    amount: uint,
    service-provider: principal,
    payment-block: uint,
    release-block: uint,
    status: (string-ascii 10),
    dispute-reason: (optional (string-ascii 100))
  }
)

(define-map service-dispute-stats
  uint
  { total-disputes: uint, resolved-disputes: uint, refund-rate: uint }
)

(define-data-var next-payment-id uint u1)
(define-data-var total-escrowed uint u0)

(define-public (escrow-payment (service-id uint) (amount uint) (service-provider principal))
  (let
    (
      (payment-id (var-get next-payment-id))
      (escrow-key { subscriber: tx-sender, service-id: service-id, payment-id: payment-id })
      (current-block stacks-block-height)
    )
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set payment-escrow escrow-key
      {
        amount: amount,
        service-provider: service-provider,
        payment-block: current-block,
        release-block: (+ current-block DISPUTE_WINDOW_BLOCKS),
        status: "escrowed",
        dispute-reason: none
      }
    )
    
    (var-set next-payment-id (+ payment-id u1))
    (var-set total-escrowed (+ (var-get total-escrowed) amount))
    (ok payment-id)
  )
)

(define-public (file-dispute (service-id uint) (payment-id uint) (reason (string-ascii 100)))
  (let
    (
      (escrow-key { subscriber: tx-sender, service-id: service-id, payment-id: payment-id })
      (escrow-data (unwrap! (map-get? payment-escrow escrow-key) ERR_ESCROW_NOT_FOUND))
    )
    (asserts! (< stacks-block-height (get release-block escrow-data)) ERR_DISPUTE_WINDOW_CLOSED)
    (asserts! (is-eq (get status escrow-data) "escrowed") ERR_DISPUTE_ALREADY_FILED)
    
    (map-set payment-escrow escrow-key
      (merge escrow-data { status: "disputed", dispute-reason: (some reason) })
    )
    
    (update-dispute-stats service-id true false)
    (ok true)
  )
)

(define-public (release-escrow (subscriber principal) (service-id uint) (payment-id uint))
  (let
    (
      (escrow-key { subscriber: subscriber, service-id: service-id, payment-id: payment-id })
      (escrow-data (unwrap! (map-get? payment-escrow escrow-key) ERR_ESCROW_NOT_FOUND))
      (platform-fee (/ (* (get amount escrow-data) PLATFORM_FEE_BASIS_POINTS) u10000))
      (provider-amount (- (get amount escrow-data) platform-fee))
    )
    (asserts! (or (>= stacks-block-height (get release-block escrow-data))
                  (is-eq tx-sender (get service-provider escrow-data))) ERR_UNAUTHORIZED_RELEASE)
    (asserts! (is-eq (get status escrow-data) "escrowed") ERR_DISPUTE_ALREADY_FILED)
    
    (try! (as-contract (stx-transfer? provider-amount tx-sender (get service-provider escrow-data))))
    
    (map-set payment-escrow escrow-key
      (merge escrow-data { status: "released" })
    )
    
    (var-set total-escrowed (- (var-get total-escrowed) (get amount escrow-data)))
    (ok provider-amount)
  )
)

(define-public (process-refund (subscriber principal) (service-id uint) (payment-id uint))
  (let
    (
      (escrow-key { subscriber: subscriber, service-id: service-id, payment-id: payment-id })
      (escrow-data (unwrap! (map-get? payment-escrow escrow-key) ERR_ESCROW_NOT_FOUND))
    )
    (asserts! (is-eq (get status escrow-data) "disputed") ERR_UNAUTHORIZED_RELEASE)
    
    (try! (as-contract (stx-transfer? (get amount escrow-data) tx-sender subscriber)))
    
    (map-set payment-escrow escrow-key
      (merge escrow-data { status: "refunded" })
    )
    
    (update-dispute-stats service-id false true)
    (var-set total-escrowed (- (var-get total-escrowed) (get amount escrow-data)))
    (ok (get amount escrow-data))
  )
)

(define-private (update-dispute-stats (service-id uint) (new-dispute bool) (resolved bool))
  (let
    (
      (current-stats (default-to { total-disputes: u0, resolved-disputes: u0, refund-rate: u0 }
        (map-get? service-dispute-stats service-id)))
      (new-total (if new-dispute (+ (get total-disputes current-stats) u1) (get total-disputes current-stats)))
      (new-resolved (if resolved (+ (get resolved-disputes current-stats) u1) (get resolved-disputes current-stats)))
    )
    (map-set service-dispute-stats service-id
      {
        total-disputes: new-total,
        resolved-disputes: new-resolved,
        refund-rate: (if (> new-total u0) (/ (* new-resolved u100) new-total) u0)
      }
    )
    true
  )
)

(define-read-only (get-escrow-status (subscriber principal) (service-id uint) (payment-id uint))
  (map-get? payment-escrow { subscriber: subscriber, service-id: service-id, payment-id: payment-id })
)

(define-read-only (get-service-trust-score (service-id uint))
  (match (map-get? service-dispute-stats service-id)
    stats (- u100 (get refund-rate stats))
    u100
  )
)
