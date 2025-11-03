;; nail-hole-statistics-visualizer
;; Graphs attempts per frame until you accept 'abstract'
;; Statistical tracking and visualization for nail hole attempts

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-frame (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-invalid-attempt (err u204))
(define-constant abstract-threshold u15)
(define-constant max-attempts-per-frame u100)

;; Data Variables
(define-data-var attempt-counter uint u0)
(define-data-var total-attempts uint u0)
(define-data-var total-successes uint u0)
(define-data-var total-failures uint u0)
(define-data-var abstract-acceptance-count uint u0)

;; Data Maps
(define-map frame-attempts
  { user: principal, frame-id: uint }
  {
    total-attempts: uint,
    successful-attempts: uint,
    failed-attempts: uint,
    last-attempt-height: uint,
    abstract-accepted: bool,
    first-attempt-height: uint
  }
)

(define-map attempt-history
  { attempt-id: uint }
  {
    user: principal,
    frame-id: uint,
    success: bool,
    x-coordinate: uint,
    y-coordinate: uint,
    deviation: uint,
    timestamp: uint,
    notes: (string-utf8 128)
  }
)

(define-map user-statistics
  { user: principal }
  {
    total-frames: uint,
    total-attempts: uint,
    success-rate: uint,
    abstract-count: uint,
    best-frame: uint,
    worst-frame: uint
  }
)

(define-map frame-metadata
  { user: principal, frame-id: uint }
  {
    frame-name: (string-ascii 50),
    target-x: uint,
    target-y: uint,
    status: (string-ascii 20)
  }
)

(define-map daily-statistics
  { date: uint }
  {
    attempts: uint,
    successes: uint,
    unique-users: uint
  }
)

;; Private Functions
(define-private (increment-attempt-counter)
  (let ((current (var-get attempt-counter)))
    (var-set attempt-counter (+ current u1))
    current
  )
)

(define-private (calculate-success-rate-internal (successes uint) (total uint))
  (if (> total u0)
    (/ (* successes u100) total)
    u0
  )
)

(define-private (get-frame-attempts-internal (user principal) (frame-id uint))
  (default-to
    {
      total-attempts: u0,
      successful-attempts: u0,
      failed-attempts: u0,
      last-attempt-height: u0,
      abstract-accepted: false,
      first-attempt-height: u0
    }
    (map-get? frame-attempts { user: user, frame-id: frame-id })
  )
)

(define-private (should-accept-abstract (attempt-count uint))
  (>= attempt-count abstract-threshold)
)

(define-private (update-user-stats (user principal) (success bool) (frame-id uint))
  (let
    (
      (current-stats (default-to
        {
          total-frames: u0,
          total-attempts: u0,
          success-rate: u0,
          abstract-count: u0,
          best-frame: u0,
          worst-frame: u0
        }
        (map-get? user-statistics { user: user })
      ))
      (new-attempts (+ (get total-attempts current-stats) u1))
      (new-successes (if success (+ u1 u0) u0))
    )
    (map-set user-statistics
      { user: user }
      (merge current-stats {
        total-attempts: new-attempts
      })
    )
    true
  )
)

;; Read-Only Functions
(define-read-only (get-frame-stats (user principal) (frame-id uint))
  (ok (map-get? frame-attempts { user: user, frame-id: frame-id }))
)

(define-read-only (get-attempt-details (attempt-id uint))
  (ok (map-get? attempt-history { attempt-id: attempt-id }))
)

(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-statistics { user: user }))
)

(define-read-only (get-frame-metadata (user principal) (frame-id uint))
  (ok (map-get? frame-metadata { user: user, frame-id: frame-id }))
)

(define-read-only (get-total-statistics)
  (ok {
    total-attempts: (var-get total-attempts),
    total-successes: (var-get total-successes),
    total-failures: (var-get total-failures),
    abstract-acceptances: (var-get abstract-acceptance-count),
    overall-success-rate: (calculate-success-rate-internal 
      (var-get total-successes) 
      (var-get total-attempts)
    )
  })
)

(define-read-only (calculate-frame-success-rate (user principal) (frame-id uint))
  (let
    (
      (frame-data (get-frame-attempts-internal user frame-id))
    )
    (ok (calculate-success-rate-internal 
      (get successful-attempts frame-data)
      (get total-attempts frame-data)
    ))
  )
)

(define-read-only (check-abstract-status (user principal) (frame-id uint))
  (let
    (
      (frame-data (get-frame-attempts-internal user frame-id))
    )
    (ok {
      should-accept: (should-accept-abstract (get total-attempts frame-data)),
      attempts: (get total-attempts frame-data),
      threshold: abstract-threshold,
      already-accepted: (get abstract-accepted frame-data)
    })
  )
)

(define-read-only (get-daily-stats (date uint))
  (ok (map-get? daily-statistics { date: date }))
)

;; Public Functions
(define-public (record-attempt (frame-id uint) (success bool) (x-coord uint) (y-coord uint) (deviation uint) (notes (string-utf8 128)))
  (let
    (
      (attempt-id (increment-attempt-counter))
      (frame-data (get-frame-attempts-internal tx-sender frame-id))
      (new-total (+ (get total-attempts frame-data) u1))
      (new-successes (if success (+ (get successful-attempts frame-data) u1) (get successful-attempts frame-data)))
      (new-failures (if success (get failed-attempts frame-data) (+ (get failed-attempts frame-data) u1)))
    )
    (asserts! (<= new-total max-attempts-per-frame) err-invalid-attempt)
    
    (map-set attempt-history
      { attempt-id: attempt-id }
      {
        user: tx-sender,
        frame-id: frame-id,
        success: success,
        x-coordinate: x-coord,
        y-coordinate: y-coord,
        deviation: deviation,
        timestamp: stacks-block-height,
        notes: notes
      }
    )
    
    (map-set frame-attempts
      { user: tx-sender, frame-id: frame-id }
      {
        total-attempts: new-total,
        successful-attempts: new-successes,
        failed-attempts: new-failures,
        last-attempt-height: stacks-block-height,
        abstract-accepted: (get abstract-accepted frame-data),
        first-attempt-height: (if (is-eq (get first-attempt-height frame-data) u0)
          stacks-block-height
          (get first-attempt-height frame-data)
        )
      }
    )
    
    (var-set total-attempts (+ (var-get total-attempts) u1))
    (if success
      (var-set total-successes (+ (var-get total-successes) u1))
      (var-set total-failures (+ (var-get total-failures) u1))
    )
    
    (update-user-stats tx-sender success frame-id)
    
    (ok attempt-id)
  )
)

(define-public (accept-abstract (frame-id uint))
  (let
    (
      (frame-data (get-frame-attempts-internal tx-sender frame-id))
    )
    (asserts! (should-accept-abstract (get total-attempts frame-data)) err-invalid-attempt)
    (asserts! (not (get abstract-accepted frame-data)) err-invalid-attempt)
    
    (map-set frame-attempts
      { user: tx-sender, frame-id: frame-id }
      (merge frame-data { abstract-accepted: true })
    )
    
    (var-set abstract-acceptance-count (+ (var-get abstract-acceptance-count) u1))
    
    (ok true)
  )
)

(define-public (set-frame-metadata (frame-id uint) (name (string-ascii 50)) (target-x uint) (target-y uint))
  (begin
    (map-set frame-metadata
      { user: tx-sender, frame-id: frame-id }
      {
        frame-name: name,
        target-x: target-x,
        target-y: target-y,
        status: "in-progress"
      }
    )
    (ok true)
  )
)

(define-public (update-frame-status (frame-id uint) (status (string-ascii 20)))
  (let
    (
      (metadata (unwrap! (map-get? frame-metadata { user: tx-sender, frame-id: frame-id }) err-not-found))
    )
    (map-set frame-metadata
      { user: tx-sender, frame-id: frame-id }
      (merge metadata { status: status })
    )
    (ok true)
  )
)

(define-public (reset-frame-attempts (frame-id uint))
  (let
    (
      (frame-data (get-frame-attempts-internal tx-sender frame-id))
    )
    (asserts! (> (get total-attempts frame-data) u0) err-not-found)
    
    (map-set frame-attempts
      { user: tx-sender, frame-id: frame-id }
      {
        total-attempts: u0,
        successful-attempts: u0,
        failed-attempts: u0,
        last-attempt-height: stacks-block-height,
        abstract-accepted: false,
        first-attempt-height: u0
      }
    )
    
    (ok true)
  )
)

;; title: nail-hole-statistics-visualizer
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

