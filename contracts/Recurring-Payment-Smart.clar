(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_SUBSCRIPTION_NOT_FOUND (err u101))
(define-constant ERR_SUBSCRIPTION_INACTIVE (err u102))
(define-constant ERR_PAYMENT_FAILED (err u103))
(define-constant ERR_INSUFFICIENT_BALANCE (err u104))
(define-constant ERR_INVALID_AMOUNT (err u105))
(define-constant ERR_INVALID_INTERVAL (err u106))
(define-constant ERR_SUBSCRIPTION_ALREADY_EXISTS (err u107))
(define-constant ERR_PAYMENT_NOT_DUE (err u108))

(define-map subscriptions
  { subscriber: principal, service-id: uint }
  {
    amount: uint,
    interval-blocks: uint,
    last-payment-block: uint,
    next-payment-block: uint,
    service-provider: principal,
    active: bool,
    total-payments: uint
  }
)

(define-map services
  uint
  {
    name: (string-ascii 50),
    provider: principal,
    base-amount: uint,
    active: bool
  }
)

(define-map user-subscriptions
  principal
  (list 50 { service-id: uint, active: bool })
)

(define-map service-subscribers
  uint
  (list 100 { subscriber: principal, active: bool })
)

(define-data-var next-service-id uint u1)
(define-data-var total-services uint u0)
(define-data-var total-subscriptions uint u0)
(define-data-var contract-balance uint u0)

(define-public (create-service (name (string-ascii 50)) (base-amount uint))
  (let
    (
      (service-id (var-get next-service-id))
    )
    (asserts! (> base-amount u0) ERR_INVALID_AMOUNT)
    (map-set services service-id
      {
        name: name,
        provider: tx-sender,
        base-amount: base-amount,
        active: true
      }
    )
    (var-set next-service-id (+ service-id u1))
    (var-set total-services (+ (var-get total-services) u1))
    (ok service-id)
  )
)

(define-public (subscribe (service-id uint) (interval-blocks uint))
  (let
    (
      (service (unwrap! (map-get? services service-id) ERR_SUBSCRIPTION_NOT_FOUND))
      (current-block stacks-block-height)
      (subscription-key { subscriber: tx-sender, service-id: service-id })
    )
    (asserts! (get active service) ERR_SUBSCRIPTION_INACTIVE)
    (asserts! (> interval-blocks u0) ERR_INVALID_INTERVAL)
    (asserts! (is-none (map-get? subscriptions subscription-key)) ERR_SUBSCRIPTION_ALREADY_EXISTS)
    (asserts! (>= (stx-get-balance tx-sender) (get base-amount service)) ERR_INSUFFICIENT_BALANCE)
    
    (try! (stx-transfer? (get base-amount service) tx-sender (get provider service)))
    
    (map-set subscriptions subscription-key
      {
        amount: (get base-amount service),
        interval-blocks: interval-blocks,
        last-payment-block: current-block,
        next-payment-block: (+ current-block interval-blocks),
        service-provider: (get provider service),
        active: true,
        total-payments: u1
      }
    )
    
    (update-user-subscriptions tx-sender service-id true)
    (update-service-subscribers service-id tx-sender true)
    (var-set total-subscriptions (+ (var-get total-subscriptions) u1))
    (ok true)
  )
)

(define-public (process-payment (subscriber principal) (service-id uint))
  (let
    (
      (subscription-key { subscriber: subscriber, service-id: service-id })
      (subscription (unwrap! (map-get? subscriptions subscription-key) ERR_SUBSCRIPTION_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (get active subscription) ERR_SUBSCRIPTION_INACTIVE)
    (asserts! (>= current-block (get next-payment-block subscription)) ERR_PAYMENT_NOT_DUE)
    (asserts! (>= (stx-get-balance subscriber) (get amount subscription)) ERR_INSUFFICIENT_BALANCE)
    
    (try! (stx-transfer? (get amount subscription) subscriber (get service-provider subscription)))
    
    (map-set subscriptions subscription-key
      (merge subscription
        {
          last-payment-block: current-block,
          next-payment-block: (+ current-block (get interval-blocks subscription)),
          total-payments: (+ (get total-payments subscription) u1)
        }
      )
    )
    (ok true)
  )
)

(define-public (cancel-subscription (service-id uint))
  (let
    (
      (subscription-key { subscriber: tx-sender, service-id: service-id })
      (subscription (unwrap! (map-get? subscriptions subscription-key) ERR_SUBSCRIPTION_NOT_FOUND))
    )
    (asserts! (get active subscription) ERR_SUBSCRIPTION_INACTIVE)
    
    (map-set subscriptions subscription-key
      (merge subscription { active: false })
    )
    
    (update-user-subscriptions tx-sender service-id false)
    (update-service-subscribers service-id tx-sender false)
    (ok true)
  )
)

(define-public (reactivate-subscription (service-id uint))
  (let
    (
      (subscription-key { subscriber: tx-sender, service-id: service-id })
      (subscription (unwrap! (map-get? subscriptions subscription-key) ERR_SUBSCRIPTION_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (not (get active subscription)) ERR_SUBSCRIPTION_ALREADY_EXISTS)
    (asserts! (>= (stx-get-balance tx-sender) (get amount subscription)) ERR_INSUFFICIENT_BALANCE)
    
    (try! (stx-transfer? (get amount subscription) tx-sender (get service-provider subscription)))
    
    (map-set subscriptions subscription-key
      (merge subscription
        {
          active: true,
          last-payment-block: current-block,
          next-payment-block: (+ current-block (get interval-blocks subscription)),
          total-payments: (+ (get total-payments subscription) u1)
        }
      )
    )
    
    (update-user-subscriptions tx-sender service-id true)
    (update-service-subscribers service-id tx-sender true)
    (ok true)
  )
)

(define-public (update-service-amount (service-id uint) (new-amount uint))
  (let
    (
      (service (unwrap! (map-get? services service-id) ERR_SUBSCRIPTION_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get provider service)) ERR_UNAUTHORIZED)
    (asserts! (> new-amount u0) ERR_INVALID_AMOUNT)
    
    (map-set services service-id
      (merge service { base-amount: new-amount })
    )
    (ok true)
  )
)

(define-public (deactivate-service (service-id uint))
  (let
    (
      (service (unwrap! (map-get? services service-id) ERR_SUBSCRIPTION_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get provider service)) ERR_UNAUTHORIZED)
    
    (map-set services service-id
      (merge service { active: false })
    )
    (ok true)
  )
)

(define-private (update-user-subscriptions (user principal) (service-id uint) (active bool))
  (let
    (
      (current-subs (default-to (list) (map-get? user-subscriptions user)))
      (filtered-subs (filter is-different-service current-subs))
      (new-sub { service-id: service-id, active: active })
    )
    (map-set user-subscriptions user (unwrap-panic (as-max-len? (append filtered-subs new-sub) u50)))
    true
  )
)

(define-private (update-service-subscribers (service-id uint) (subscriber principal) (active bool))
  (let
    (
      (current-subs (default-to (list) (map-get? service-subscribers service-id)))
      (filtered-subs (filter is-different-subscriber current-subs))
      (new-sub { subscriber: subscriber, active: active })
    )
    (map-set service-subscribers service-id (unwrap-panic (as-max-len? (append filtered-subs new-sub) u100)))
    true
  )
)

(define-private (is-different-service (sub { service-id: uint, active: bool }))
  (not (is-eq (get service-id sub) (var-get next-service-id)))
)

(define-private (is-different-subscriber (sub { subscriber: principal, active: bool }))
  (not (is-eq (get subscriber sub) tx-sender))
)

(define-read-only (get-subscription (subscriber principal) (service-id uint))
  (map-get? subscriptions { subscriber: subscriber, service-id: service-id })
)

(define-read-only (get-service (service-id uint))
  (map-get? services service-id)
)

(define-read-only (get-user-subscriptions (user principal))
  (map-get? user-subscriptions user)
)

(define-read-only (get-service-subscribers (service-id uint))
  (map-get? service-subscribers service-id)
)

(define-read-only (is-payment-due (subscriber principal) (service-id uint))
  (match (map-get? subscriptions { subscriber: subscriber, service-id: service-id })
    subscription (and 
      (get active subscription)
      (>= stacks-block-height (get next-payment-block subscription))
    )
    false
  )
)

(define-read-only (get-contract-stats)
  {
    total-services: (var-get total-services),
    total-subscriptions: (var-get total-subscriptions),
    next-service-id: (var-get next-service-id)
  }
)
