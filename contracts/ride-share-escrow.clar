;; Ride-Share Payment Escrow Contract
;; Manages escrow payments for ride-sharing platform

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-trip-not-found (err u101))
(define-constant err-invalid-state (err u102))
(define-constant err-insufficient-payment (err u103))
(define-constant err-already-completed (err u104))
(define-constant err-invalid-rating (err u105))
(define-constant err-payment-failed (err u106))
(define-constant err-refund-failed (err u107))
(define-constant err-invalid-amount (err u108))
(define-constant err-driver-conflict (err u109))
(define-constant err-passenger-conflict (err u110))

;; Minimum payment amount (in microSTX)
(define-constant min-trip-payment u1000000)

;; Platform fee percentage (2%)
(define-constant platform-fee-percent u2)

;; Data Variables
(define-data-var trip-nonce uint u0)
(define-data-var platform-wallet principal contract-owner)
(define-data-var total-platform-fees uint u0)

;; Trip status enum
(define-constant status-pending "pending")
(define-constant status-accepted "accepted")
(define-constant status-in-progress "in-progress")
(define-constant status-completed "completed")
(define-constant status-cancelled "cancelled")
(define-constant status-disputed "disputed")

;; Data Maps
(define-map trips
  uint
  {
    passenger: principal,
    driver: (optional principal),
    amount: uint,
    status: (string-ascii 20),
    created-at: uint,
    accepted-at: (optional uint),
    started-at: (optional uint),
    completed-at: (optional uint),
    driver-confirmed: bool,
    passenger-confirmed: bool,
    pickup-location: (string-ascii 100),
    dropoff-location: (string-ascii 100),
    cancelled-by: (optional principal)
  }
)

(define-map user-trip-history
  principal
  (list 100 uint)
)

(define-map driver-stats
  principal
  {
    total-trips: uint,
    total-earnings: uint,
    rating-sum: uint,
    rating-count: uint
  }
)

(define-map passenger-stats
  principal
  {
    total-trips: uint,
    total-spent: uint
  }
)

(define-map active-trips
  principal
  uint
)

;; Private Functions

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount platform-fee-percent) u100)
)

(define-private (calculate-driver-payment (amount uint))
  (- amount (calculate-platform-fee amount))
)

(define-private (add-trip-to-history (user principal) (trip-id uint))
  (let
    (
      (current-history (default-to (list) (map-get? user-trip-history user)))
    )
    (map-set user-trip-history user (unwrap-panic (as-max-len? (append current-history trip-id) u100)))
  )
)

(define-private (update-driver-stats (driver principal) (amount uint) (rating uint))
  (let
    (
      (current-stats (default-to 
        {total-trips: u0, total-earnings: u0, rating-sum: u0, rating-count: u0}
        (map-get? driver-stats driver)
      ))
      (driver-payment (calculate-driver-payment amount))
    )
    (map-set driver-stats driver {
      total-trips: (+ (get total-trips current-stats) u1),
      total-earnings: (+ (get total-earnings current-stats) driver-payment),
      rating-sum: (+ (get rating-sum current-stats) rating),
      rating-count: (+ (get rating-count current-stats) u1)
    })
  )
)

(define-private (update-passenger-stats (passenger principal) (amount uint))
  (let
    (
      (current-stats (default-to 
        {total-trips: u0, total-spent: u0}
        (map-get? passenger-stats passenger)
      ))
    )
    (map-set passenger-stats passenger {
      total-trips: (+ (get total-trips current-stats) u1),
      total-spent: (+ (get total-spent current-stats) amount)
    })
  )
)

;; Public Functions

(define-public (create-trip (amount uint) (driver principal) (pickup (string-ascii 100)) (dropoff (string-ascii 100)))
  (let
    (
      (trip-id (+ (var-get trip-nonce) u1))
      (passenger tx-sender)
    )
    (asserts! (>= amount min-trip-payment) err-invalid-amount)
    (asserts! (not (is-eq passenger driver)) err-driver-conflict)
    
    ;; Transfer payment to contract
    (try! (stx-transfer? amount passenger (as-contract tx-sender)))
    
    ;; Create trip record
    (map-set trips trip-id {
      passenger: passenger,
      driver: (some driver),
      amount: amount,
      status: status-pending,
      created-at: stacks-block-height,
      accepted-at: none,
      started-at: none,
      completed-at: none,
      driver-confirmed: false,
      passenger-confirmed: false,
      pickup-location: pickup,
      dropoff-location: dropoff,
      cancelled-by: none
    })
    
    ;; Update tracking
    (var-set trip-nonce trip-id)
    (add-trip-to-history passenger trip-id)
    (add-trip-to-history driver trip-id)
    (map-set active-trips passenger trip-id)
    
    (ok trip-id)
  )
)

(define-public (accept-trip (trip-id uint))
  (let
    (
      (trip (unwrap! (map-get? trips trip-id) err-trip-not-found))
      (driver tx-sender)
    )
    (asserts! (is-eq (get status trip) status-pending) err-invalid-state)
    (asserts! (is-eq (some driver) (get driver trip)) err-not-authorized)
    
    ;; Update trip status
    (map-set trips trip-id (merge trip {
      status: status-accepted,
      accepted-at: (some stacks-block-height)
    }))
    
    (map-set active-trips driver trip-id)
    (ok true)
  )
)

(define-public (start-trip (trip-id uint))
  (let
    (
      (trip (unwrap! (map-get? trips trip-id) err-trip-not-found))
      (driver tx-sender)
    )
    (asserts! (is-eq (get status trip) status-accepted) err-invalid-state)
    (asserts! (is-eq (some driver) (get driver trip)) err-not-authorized)
    
    ;; Update trip status
    (map-set trips trip-id (merge trip {
      status: status-in-progress,
      started-at: (some stacks-block-height)
    }))
    
    (ok true)
  )
)

(define-public (complete-trip-driver (trip-id uint))
  (let
    (
      (trip (unwrap! (map-get? trips trip-id) err-trip-not-found))
      (driver tx-sender)
    )
    (asserts! (is-eq (get status trip) status-in-progress) err-invalid-state)
    (asserts! (is-eq (some driver) (get driver trip)) err-not-authorized)
    (asserts! (not (get driver-confirmed trip)) err-already-completed)
    
    ;; Mark driver as confirmed
    (map-set trips trip-id (merge trip {
      driver-confirmed: true
    }))
    
    (ok true)
  )
)

(define-public (complete-trip-passenger (trip-id uint) (rating uint))
  (let
    (
      (trip (unwrap! (map-get? trips trip-id) err-trip-not-found))
      (passenger tx-sender)
      (driver (unwrap! (get driver trip) err-not-authorized))
      (amount (get amount trip))
      (platform-fee (calculate-platform-fee amount))
      (driver-payment (calculate-driver-payment amount))
    )
    (asserts! (is-eq (get status trip) status-in-progress) err-invalid-state)
    (asserts! (is-eq passenger (get passenger trip)) err-not-authorized)
    (asserts! (get driver-confirmed trip) err-invalid-state)
    (asserts! (not (get passenger-confirmed trip)) err-already-completed)
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
    
    ;; Transfer payment to driver
    (try! (as-contract (stx-transfer? driver-payment tx-sender driver)))
    
    ;; Transfer platform fee
    (try! (as-contract (stx-transfer? platform-fee tx-sender (var-get platform-wallet))))
    
    ;; Update trip status
    (map-set trips trip-id (merge trip {
      status: status-completed,
      passenger-confirmed: true,
      completed-at: (some stacks-block-height)
    }))
    
    ;; Update statistics
    (update-driver-stats driver amount rating)
    (update-passenger-stats passenger amount)
    (var-set total-platform-fees (+ (var-get total-platform-fees) platform-fee))
    
    ;; Clear active trips
    (map-delete active-trips passenger)
    (map-delete active-trips driver)
    
    (ok true)
  )
)

(define-public (cancel-trip (trip-id uint))
  (let
    (
      (trip (unwrap! (map-get? trips trip-id) err-trip-not-found))
      (caller tx-sender)
      (passenger (get passenger trip))
      (amount (get amount trip))
    )
    ;; Can only cancel if pending or accepted
    (asserts! (or 
      (is-eq (get status trip) status-pending)
      (is-eq (get status trip) status-accepted)
    ) err-invalid-state)
    
    ;; Only passenger or driver can cancel
    (asserts! (or 
      (is-eq caller passenger)
      (is-eq (some caller) (get driver trip))
    ) err-not-authorized)
    
    ;; Refund passenger
    (try! (as-contract (stx-transfer? amount tx-sender passenger)))
    
    ;; Update trip status
    (map-set trips trip-id (merge trip {
      status: status-cancelled,
      cancelled-by: (some caller)
    }))
    
    ;; Clear active trips
    (map-delete active-trips passenger)
    (match (get driver trip)
      driver-principal (map-delete active-trips driver-principal)
      true
    )
    
    (ok true)
  )
)

(define-public (dispute-trip (trip-id uint))
  (let
    (
      (trip (unwrap! (map-get? trips trip-id) err-trip-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq (get status trip) status-in-progress) err-invalid-state)
    (asserts! (or 
      (is-eq caller (get passenger trip))
      (is-eq (some caller) (get driver trip))
    ) err-not-authorized)
    
    ;; Mark trip as disputed
    (map-set trips trip-id (merge trip {
      status: status-disputed
    }))
    
    (ok true)
  )
)

(define-public (resolve-dispute (trip-id uint) (refund-passenger bool))
  (let
    (
      (trip (unwrap! (map-get? trips trip-id) err-trip-not-found))
      (passenger (get passenger trip))
      (driver (unwrap! (get driver trip) err-not-authorized))
      (amount (get amount trip))
      (platform-fee (calculate-platform-fee amount))
      (driver-payment (calculate-driver-payment amount))
    )
    (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
    (asserts! (is-eq (get status trip) status-disputed) err-invalid-state)
    
    (if refund-passenger
      ;; Refund to passenger
      (begin
        (try! (as-contract (stx-transfer? amount tx-sender passenger)))
        (map-set trips trip-id (merge trip {
          status: status-cancelled
        }))
      )
      ;; Pay driver
      (begin
        (try! (as-contract (stx-transfer? driver-payment tx-sender driver)))
        (try! (as-contract (stx-transfer? platform-fee tx-sender (var-get platform-wallet))))
        (map-set trips trip-id (merge trip {
          status: status-completed,
          completed-at: (some stacks-block-height)
        }))
        (update-driver-stats driver amount u3)
        (update-passenger-stats passenger amount)
        (var-set total-platform-fees (+ (var-get total-platform-fees) platform-fee))
      )
    )
    
    ;; Clear active trips
    (map-delete active-trips passenger)
    (map-delete active-trips driver)
    
    (ok true)
  )
)

(define-public (set-platform-wallet (new-wallet principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
    (var-set platform-wallet new-wallet)
    (ok true)
  )
)

;; Read-Only Functions

(define-read-only (get-trip-details (trip-id uint))
  (ok (map-get? trips trip-id))
)

(define-read-only (get-user-trip-history (user principal))
  (ok (map-get? user-trip-history user))
)

(define-read-only (get-driver-stats (driver principal))
  (ok (map-get? driver-stats driver))
)

(define-read-only (get-passenger-stats (passenger principal))
  (ok (map-get? passenger-stats passenger))
)

(define-read-only (get-active-trip (user principal))
  (ok (map-get? active-trips user))
)

(define-read-only (is-trip-active (trip-id uint))
  (match (map-get? trips trip-id)
    trip (ok (or 
      (is-eq (get status trip) status-pending)
      (is-eq (get status trip) status-accepted)
      (is-eq (get status trip) status-in-progress)
    ))
    (ok false)
  )
)

(define-read-only (get-platform-fees)
  (ok (var-get total-platform-fees))
)

(define-read-only (get-trip-nonce)
  (ok (var-get trip-nonce))
)

(define-read-only (calculate-trip-cost (amount uint))
  (ok {
    total: amount,
    driver-payment: (calculate-driver-payment amount),
    platform-fee: (calculate-platform-fee amount)
  })
)

;; title: ride-share-escrow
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

