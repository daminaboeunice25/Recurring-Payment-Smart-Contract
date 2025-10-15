(define-map service-analytics
  uint
  {
    total-revenue: uint,
    active-subscribers: uint,
    churned-subscribers: uint,
    total-payments-processed: uint,
    average-subscription-lifespan: uint,
    monthly-recurring-revenue: uint,
    last-updated-block: uint
  }
)

(define-map platform-metrics
  uint
  {
    total-platform-revenue: uint,
    total-active-subscriptions: uint,
    total-churned-subscriptions: uint,
    average-payment-success-rate: uint,
    top-performing-service-id: uint,
    last-metrics-update: uint
  }
)

(define-data-var current-month uint u1)
(define-data-var total-platform-payments uint u0)

(define-private (calculate-mrr (service-id uint))
  (let
    (
      (analytics (default-to 
        { total-revenue: u0, active-subscribers: u0, churned-subscribers: u0, 
          total-payments-processed: u0, average-subscription-lifespan: u0, 
          monthly-recurring-revenue: u0, last-updated-block: u0 }
        (map-get? service-analytics service-id)
      ))
      (blocks-per-month u4320)
      (current-block stacks-block-height)
      (time-diff (/ (- current-block (get last-updated-block analytics)) blocks-per-month))
    )
    (if (> (get active-subscribers analytics) u0)
      (/ (get total-revenue analytics) (if (> time-diff u0) time-diff u1))
      u0
    )
  )
)

(define-private (update-service-analytics (service-id uint) (revenue-change uint) (subscriber-change int) (is-churn bool))
  (let
    (
      (current-analytics (default-to 
        { total-revenue: u0, active-subscribers: u0, churned-subscribers: u0, 
          total-payments-processed: u0, average-subscription-lifespan: u0, 
          monthly-recurring-revenue: u0, last-updated-block: stacks-block-height }
        (map-get? service-analytics service-id)
      ))
      (new-active (if (>= subscriber-change 0)
        (+ (get active-subscribers current-analytics) (to-uint subscriber-change))
        (- (get active-subscribers current-analytics) (to-uint (- subscriber-change)))
      ))
      (new-churned (if is-churn 
        (+ (get churned-subscribers current-analytics) u1)
        (get churned-subscribers current-analytics)
      ))
    )
    (map-set service-analytics service-id
      {
        total-revenue: (+ (get total-revenue current-analytics) revenue-change),
        active-subscribers: new-active,
        churned-subscribers: new-churned,
        total-payments-processed: (+ (get total-payments-processed current-analytics) u1),
        average-subscription-lifespan: (calculate-average-lifespan service-id),
        monthly-recurring-revenue: (calculate-mrr service-id),
        last-updated-block: stacks-block-height
      }
    )
    true
  )
)

(define-private (calculate-average-lifespan (service-id uint))
  (let
    (
      (analytics (unwrap-panic (map-get? service-analytics service-id)))
      (total-subs (+ (get active-subscribers analytics) (get churned-subscribers analytics)))
    )
    (if (> total-subs u0)
      (/ (get total-payments-processed analytics) total-subs)
      u0
    )
  )
)

(define-public (track-subscription-event (service-id uint) (event-type (string-ascii 20)) (amount uint))
  (begin
    (if (is-eq event-type "payment")
      (update-service-analytics service-id amount 0 false)
      (if (is-eq event-type "subscribe")
        (update-service-analytics service-id amount 1 false)
        (if (is-eq event-type "cancel")
          (update-service-analytics service-id u0 -1 true)
          false
        )
      )
    )
    (var-set total-platform-payments (+ (var-get total-platform-payments) u1))
    (ok true)
  )
)

(define-read-only (get-service-analytics (service-id uint))
  (map-get? service-analytics service-id)
)

(define-read-only (get-service-performance-score (service-id uint))
  (match (map-get? service-analytics service-id)
    analytics
      (let
        (
          (retention-rate (if (> (+ (get active-subscribers analytics) (get churned-subscribers analytics)) u0)
            (/ (* (get active-subscribers analytics) u100) 
               (+ (get active-subscribers analytics) (get churned-subscribers analytics)))
            u0
          ))
          (raw-revenue-score (/ (get monthly-recurring-revenue analytics) u10))
          (revenue-score (if (> raw-revenue-score u100) u100 raw-revenue-score))
        )
        (some (/ (+ retention-rate revenue-score) u2))
      )
    none
  )
)

(define-read-only (get-platform-overview)
  (let
    (
      (service1-revenue (get-service-revenue u1))
      (service2-revenue (get-service-revenue u2))
      (service3-revenue (get-service-revenue u3))
      (total-revenue (+ service1-revenue (+ service2-revenue service3-revenue)))
    )
    {
      total-services-tracked: (var-get current-month),
      total-platform-payments: (var-get total-platform-payments),
      estimated-total-revenue: total-revenue,
      current-block: stacks-block-height
    }
  )
)

(define-private (get-service-revenue (service-id uint))
  (match (map-get? service-analytics service-id)
    analytics (get total-revenue analytics)
    u0
  )
)