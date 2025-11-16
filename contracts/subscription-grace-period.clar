(define-constant ERR_NOT_IN_GRACE (err u400))
(define-constant ERR_GRACE_EXPIRED (err u401))
(define-constant ERR_GRACE_ACTIVE (err u402))
(define-constant ERR_INVALID_GRACE_PERIOD (err u403))
(define-constant ERR_UNAUTHORIZED_ACCESS (err u404))

(define-constant MAX_GRACE_BLOCKS u2880)
(define-constant DEFAULT_GRACE_BLOCKS u1440)

(define-map grace-periods
  { subscriber: principal, service-id: uint }
  {
    entered-block: uint,
    expiry-block: uint,
    failed-amount: uint,
    retry-count: uint,
    provider: principal,
    auto-deactivate: bool
  }
)

(define-map service-grace-configs
  uint
  { grace-blocks: uint, max-retries: uint, grace-enabled: bool }
)

(define-public (configure-service-grace (service-id uint) (grace-blocks uint) (max-retries uint))
  (begin
    (asserts! (<= grace-blocks MAX_GRACE_BLOCKS) ERR_INVALID_GRACE_PERIOD)
    (map-set service-grace-configs service-id
      { grace-blocks: grace-blocks, max-retries: max-retries, grace-enabled: true }
    )
    (ok true)
  )
)

(define-public (enter-grace-period (subscriber principal) (service-id uint) (failed-amount uint) (provider principal))
  (let
    (
      (grace-key { subscriber: subscriber, service-id: service-id })
      (config (default-to { grace-blocks: DEFAULT_GRACE_BLOCKS, max-retries: u3, grace-enabled: true }
        (map-get? service-grace-configs service-id)))
      (current-block stacks-block-height)
    )
    (asserts! (get grace-enabled config) ERR_INVALID_GRACE_PERIOD)
    (asserts! (is-none (map-get? grace-periods grace-key)) ERR_GRACE_ACTIVE)
    
    (map-set grace-periods grace-key
      {
        entered-block: current-block,
        expiry-block: (+ current-block (get grace-blocks config)),
        failed-amount: failed-amount,
        retry-count: u0,
        provider: provider,
        auto-deactivate: true
      }
    )
    (ok (get grace-blocks config))
  )
)

(define-public (retry-grace-payment (service-id uint))
  (let
    (
      (grace-key { subscriber: tx-sender, service-id: service-id })
      (grace-data (unwrap! (map-get? grace-periods grace-key) ERR_NOT_IN_GRACE))
      (config (unwrap! (map-get? service-grace-configs service-id) ERR_INVALID_GRACE_PERIOD))
    )
    (asserts! (< stacks-block-height (get expiry-block grace-data)) ERR_GRACE_EXPIRED)
    (asserts! (< (get retry-count grace-data) (get max-retries config)) ERR_GRACE_EXPIRED)
    (asserts! (>= (stx-get-balance tx-sender) (get failed-amount grace-data)) (err u104))
    
    (try! (stx-transfer? (get failed-amount grace-data) tx-sender (get provider grace-data)))
    (map-delete grace-periods grace-key)
    (ok true)
  )
)

(define-public (exit-grace-period (subscriber principal) (service-id uint))
  (let
    (
      (grace-key { subscriber: subscriber, service-id: service-id })
      (grace-data (unwrap! (map-get? grace-periods grace-key) ERR_NOT_IN_GRACE))
    )
    (asserts! (or (is-eq tx-sender subscriber) (is-eq tx-sender (get provider grace-data))) 
      ERR_UNAUTHORIZED_ACCESS)
    (map-delete grace-periods grace-key)
    (ok true)
  )
)

(define-read-only (get-grace-status (subscriber principal) (service-id uint))
  (map-get? grace-periods { subscriber: subscriber, service-id: service-id })
)

(define-read-only (is-in-grace-period (subscriber principal) (service-id uint))
  (is-some (map-get? grace-periods { subscriber: subscriber, service-id: service-id }))
)

(define-read-only (grace-time-remaining (subscriber principal) (service-id uint))
  (match (map-get? grace-periods { subscriber: subscriber, service-id: service-id })
    grace-data
      (if (>= stacks-block-height (get expiry-block grace-data))
        (some u0)
        (some (- (get expiry-block grace-data) stacks-block-height))
      )
    none
  )
)

(define-read-only (get-service-grace-config (service-id uint))
  (map-get? service-grace-configs service-id)
)
