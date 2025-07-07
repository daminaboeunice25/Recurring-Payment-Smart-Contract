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

(define-constant ERR_INSUFFICIENT_REWARDS (err u109))
(define-constant ERR_INVALID_REDEMPTION_AMOUNT (err u110))
(define-constant REWARD_POINTS_PER_PAYMENT u10)
(define-constant LOYALTY_MULTIPLIER_THRESHOLD u12)
(define-constant LOYALTY_BONUS_MULTIPLIER u2)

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


(define-map user-rewards
  principal
  {
    total-points: uint,
    redeemed-points: uint,
    consecutive-payments: uint,
    last-reward-block: uint
  }
)

(define-map redemption-rates
  uint
  {
    points-required: uint,
    discount-percentage: uint
  }
)

(define-private (initialize-reward-rates)
  (begin
    (map-set redemption-rates u1 { points-required: u50, discount-percentage: u5 })
    (map-set redemption-rates u2 { points-required: u100, discount-percentage: u10 })
    (map-set redemption-rates u3 { points-required: u200, discount-percentage: u20 })
    true
  )
)

(define-private (calculate-reward-points (consecutive-payments uint))
  (if (>= consecutive-payments LOYALTY_MULTIPLIER_THRESHOLD)
    (* REWARD_POINTS_PER_PAYMENT LOYALTY_BONUS_MULTIPLIER)
    REWARD_POINTS_PER_PAYMENT
  )
)

(define-private (update-user-rewards (user principal) (payment-amount uint))
  (let
    (
      (current-rewards (default-to 
        { total-points: u0, redeemed-points: u0, consecutive-payments: u0, last-reward-block: u0 }
        (map-get? user-rewards user)
      ))
      (new-consecutive (+ (get consecutive-payments current-rewards) u1))
      (points-earned (calculate-reward-points new-consecutive))
    )
    (map-set user-rewards user
      {
        total-points: (+ (get total-points current-rewards) points-earned),
        redeemed-points: (get redeemed-points current-rewards),
        consecutive-payments: new-consecutive,
        last-reward-block: stacks-block-height
      }
    )
    points-earned
  )
)

(define-public (redeem-reward-discount (service-id uint) (discount-tier uint))
  (let
    (
      (subscription-key { subscriber: tx-sender, service-id: service-id })
      (subscription (unwrap! (map-get? subscriptions subscription-key) ERR_SUBSCRIPTION_NOT_FOUND))
      (user-reward-data (unwrap! (map-get? user-rewards tx-sender) ERR_INSUFFICIENT_REWARDS))
      (redemption-rate (unwrap! (map-get? redemption-rates discount-tier) ERR_INVALID_REDEMPTION_AMOUNT))
      (available-points (- (get total-points user-reward-data) (get redeemed-points user-reward-data)))
      (discount-amount (/ (* (get amount subscription) (get discount-percentage redemption-rate)) u100))
      (discounted-payment (- (get amount subscription) discount-amount))
    )
    (asserts! (get active subscription) ERR_SUBSCRIPTION_INACTIVE)
    (asserts! (>= available-points (get points-required redemption-rate)) ERR_INSUFFICIENT_REWARDS)
    (asserts! (>= stacks-block-height (get next-payment-block subscription)) ERR_PAYMENT_NOT_DUE)
    (asserts! (>= (stx-get-balance tx-sender) discounted-payment) ERR_INSUFFICIENT_BALANCE)
    
    (try! (stx-transfer? discounted-payment tx-sender (get service-provider subscription)))
    
    (map-set user-rewards tx-sender
      (merge user-reward-data
        { redeemed-points: (+ (get redeemed-points user-reward-data) (get points-required redemption-rate)) }
      )
    )
    
    (map-set subscriptions subscription-key
      (merge subscription
        {
          last-payment-block: stacks-block-height,
          next-payment-block: (+ stacks-block-height (get interval-blocks subscription)),
          total-payments: (+ (get total-payments subscription) u1)
        }
      )
    )
    
    (update-user-rewards tx-sender discounted-payment)
    (ok { discount-applied: discount-amount, points-used: (get points-required redemption-rate) })
  )
)

(define-read-only (get-user-rewards (user principal))
  (map-get? user-rewards user)
)

(define-read-only (get-available-reward-points (user principal))
  (match (map-get? user-rewards user)
    reward-data (- (get total-points reward-data) (get redeemed-points reward-data))
    u0
  )
)

(define-read-only (get-redemption-rate (tier uint))
  (map-get? redemption-rates tier)
)

(define-read-only (calculate-discount-preview (user principal) (service-id uint) (discount-tier uint))
  (match (map-get? subscriptions { subscriber: user, service-id: service-id })
    subscription
      (match (map-get? redemption-rates discount-tier)
        rate
          (some {
            original-amount: (get amount subscription),
            discount-percentage: (get discount-percentage rate),
            discount-amount: (/ (* (get amount subscription) (get discount-percentage rate)) u100),
            final-amount: (- (get amount subscription) 
              (/ (* (get amount subscription) (get discount-percentage rate)) u100)),
            points-required: (get points-required rate)
          })
        none
      )
    none
  )
)

(initialize-reward-rates)
