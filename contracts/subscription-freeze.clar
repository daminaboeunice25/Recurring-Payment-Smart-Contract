(define-constant ERR_SUBSCRIPTION_NOT_FOUND (err u300))
(define-constant ERR_UNAUTHORIZED (err u301))
(define-constant ERR_ALREADY_FROZEN (err u302))
(define-constant ERR_NOT_FROZEN (err u303))
(define-constant ERR_FREEZE_LIMIT_EXCEEDED (err u304))
(define-constant ERR_INVALID_FREEZE_DURATION (err u305))

(define-constant MAX_FREEZE_DURATION u14400)
(define-constant MAX_FREEZES_PER_YEAR u4)

(define-map frozen-subscriptions
  { subscriber: principal, service-id: uint }
  {
    frozen-by: principal,
    freeze-reason: (string-ascii 100),
    freeze-block: uint,
    unfreeze-block: uint,
    provider-initiated: bool,
    freeze-count: uint,
    last-freeze-year-block: uint
  }
)

(define-map freeze-history
  { subscriber: principal, service-id: uint }
  (list 10 { frozen-at: uint, unfrozen-at: uint, duration: uint })
)

(define-public (freeze-subscription (service-id uint) (reason (string-ascii 100)) (duration-blocks uint))
  (let
    (
      (freeze-key { subscriber: tx-sender, service-id: service-id })
      (current-block stacks-block-height)
      (current-freeze (map-get? frozen-subscriptions freeze-key))
      (year-in-blocks u52560)
    )
    (asserts! (is-none current-freeze) ERR_ALREADY_FROZEN)
    (asserts! (and (> duration-blocks u0) (<= duration-blocks MAX_FREEZE_DURATION)) ERR_INVALID_FREEZE_DURATION)
    (asserts! (<= duration-blocks MAX_FREEZE_DURATION) ERR_INVALID_FREEZE_DURATION)
    
    (map-set frozen-subscriptions freeze-key
      {
        frozen-by: tx-sender,
        freeze-reason: reason,
        freeze-block: current-block,
        unfreeze-block: (+ current-block duration-blocks),
        provider-initiated: false,
        freeze-count: u1,
        last-freeze-year-block: current-block
      }
    )
    (ok true)
  )
)

(define-public (provider-freeze-subscription (subscriber principal) (service-id uint) (reason (string-ascii 100)))
  (let
    (
      (freeze-key { subscriber: subscriber, service-id: service-id })
      (current-block stacks-block-height)
    )
    (asserts! (is-none (map-get? frozen-subscriptions freeze-key)) ERR_ALREADY_FROZEN)
    
    (map-set frozen-subscriptions freeze-key
      {
        frozen-by: tx-sender,
        freeze-reason: reason,
        freeze-block: current-block,
        unfreeze-block: u0,
        provider-initiated: true,
        freeze-count: u1,
        last-freeze-year-block: current-block
      }
    )
    (ok true)
  )
)

(define-public (unfreeze-subscription (subscriber principal) (service-id uint))
  (let
    (
      (freeze-key { subscriber: subscriber, service-id: service-id })
      (freeze-data (unwrap! (map-get? frozen-subscriptions freeze-key) ERR_NOT_FROZEN))
      (current-block stacks-block-height)
    )
    (asserts! 
      (or 
        (is-eq tx-sender subscriber)
        (is-eq tx-sender (get frozen-by freeze-data))
        (and (not (get provider-initiated freeze-data)) (>= current-block (get unfreeze-block freeze-data)))
      ) 
      ERR_UNAUTHORIZED
    )
    
    (record-freeze-history freeze-key freeze-data current-block)
    (map-delete frozen-subscriptions freeze-key)
    (ok true)
  )
)

(define-private (record-freeze-history (freeze-key { subscriber: principal, service-id: uint }) 
                                       (freeze-data { frozen-by: principal, freeze-reason: (string-ascii 100), 
                                                      freeze-block: uint, unfreeze-block: uint, 
                                                      provider-initiated: bool, freeze-count: uint, 
                                                      last-freeze-year-block: uint })
                                       (unfreeze-block uint))
  (let
    (
      (current-history (default-to (list) (map-get? freeze-history freeze-key)))
      (duration (- unfreeze-block (get freeze-block freeze-data)))
      (new-entry { frozen-at: (get freeze-block freeze-data), unfrozen-at: unfreeze-block, duration: duration })
    )
    (map-set freeze-history freeze-key 
      (unwrap-panic (as-max-len? (append current-history new-entry) u10))
    )
    true
  )
)

(define-read-only (is-subscription-frozen (subscriber principal) (service-id uint))
  (is-some (map-get? frozen-subscriptions { subscriber: subscriber, service-id: service-id }))
)

(define-read-only (get-freeze-details (subscriber principal) (service-id uint))
  (map-get? frozen-subscriptions { subscriber: subscriber, service-id: service-id })
)

(define-read-only (get-freeze-history (subscriber principal) (service-id uint))
  (map-get? freeze-history { subscriber: subscriber, service-id: service-id })
)

(define-read-only (can-process-payment (subscriber principal) (service-id uint))
  (not (is-subscription-frozen subscriber service-id))
)