;; paper-template-field-mapper
;; Covers every wall with craft paper and self-doubt
;; Manages template mapping process for gallery wall layouts

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-dimensions (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-template (err u105))

;; Data Variables
(define-data-var template-counter uint u0)
(define-data-var field-counter uint u0)
(define-data-var total-templates uint u0)

;; Data Maps
(define-map templates
  { template-id: uint }
  {
    owner: principal,
    name: (string-ascii 50),
    width: uint,
    height: uint,
    frame-count: uint,
    surface-coverage: uint,
    created-at: uint,
    active: bool
  }
)

(define-map template-fields
  { template-id: uint, field-id: uint }
  {
    x-position: uint,
    y-position: uint,
    field-width: uint,
    field-height: uint,
    frame-number: uint,
    mapped: bool
  }
)

(define-map user-templates
  { user: principal, index: uint }
  { template-id: uint }
)

(define-map user-template-count
  { user: principal }
  { count: uint }
)

(define-map template-metadata
  { template-id: uint }
  {
    description: (string-utf8 256),
    revision: uint,
    last-updated: uint
  }
)

;; Private Functions
(define-private (validate-dimensions (width uint) (height uint))
  (and (> width u0) (> height u0) (<= width u10000) (<= height u10000))
)

(define-private (calculate-surface-area (width uint) (height uint))
  (* width height)
)

(define-private (increment-template-counter)
  (let ((current (var-get template-counter)))
    (var-set template-counter (+ current u1))
    current
  )
)

(define-private (increment-field-counter)
  (let ((current (var-get field-counter)))
    (var-set field-counter (+ current u1))
    current
  )
)

(define-private (get-user-template-count-internal (user principal))
  (default-to u0
    (get count (map-get? user-template-count { user: user }))
  )
)

;; Read-Only Functions
(define-read-only (get-template (template-id uint))
  (ok (map-get? templates { template-id: template-id }))
)

(define-read-only (get-template-field (template-id uint) (field-id uint))
  (ok (map-get? template-fields { template-id: template-id, field-id: field-id }))
)

(define-read-only (get-template-metadata (template-id uint))
  (ok (map-get? template-metadata { template-id: template-id }))
)

(define-read-only (get-user-template (user principal) (index uint))
  (ok (map-get? user-templates { user: user, index: index }))
)

(define-read-only (get-user-template-count (user principal))
  (ok (get-user-template-count-internal user))
)

(define-read-only (get-total-templates)
  (ok (var-get total-templates))
)

(define-read-only (calculate-coverage-percentage (template-id uint) (wall-width uint) (wall-height uint))
  (let
    (
      (template-data (unwrap! (map-get? templates { template-id: template-id }) err-not-found))
      (template-area (calculate-surface-area (get width template-data) (get height template-data)))
      (wall-area (calculate-surface-area wall-width wall-height))
    )
    (if (> wall-area u0)
      (ok (/ (* template-area u100) wall-area))
      err-invalid-dimensions
    )
  )
)

;; Public Functions
(define-public (create-template (name (string-ascii 50)) (width uint) (height uint) (frame-count uint))
  (let
    (
      (template-id (increment-template-counter))
      (user-count (get-user-template-count-internal tx-sender))
      (surface-coverage (calculate-surface-area width height))
    )
    (asserts! (validate-dimensions width height) err-invalid-dimensions)
    (asserts! (> frame-count u0) err-invalid-template)
    
    (map-set templates
      { template-id: template-id }
      {
        owner: tx-sender,
        name: name,
        width: width,
        height: height,
        frame-count: frame-count,
        surface-coverage: surface-coverage,
        created-at: stacks-block-height,
        active: true
      }
    )
    
    (map-set user-templates
      { user: tx-sender, index: user-count }
      { template-id: template-id }
    )
    
    (map-set user-template-count
      { user: tx-sender }
      { count: (+ user-count u1) }
    )
    
    (var-set total-templates (+ (var-get total-templates) u1))
    
    (ok template-id)
  )
)

(define-public (map-field (template-id uint) (x-pos uint) (y-pos uint) (field-width uint) (field-height uint) (frame-num uint))
  (let
    (
      (template-data (unwrap! (map-get? templates { template-id: template-id }) err-not-found))
      (field-id (increment-field-counter))
    )
    (asserts! (is-eq tx-sender (get owner template-data)) err-unauthorized)
    (asserts! (validate-dimensions field-width field-height) err-invalid-dimensions)
    (asserts! (<= frame-num (get frame-count template-data)) err-invalid-template)
    
    (map-set template-fields
      { template-id: template-id, field-id: field-id }
      {
        x-position: x-pos,
        y-position: y-pos,
        field-width: field-width,
        field-height: field-height,
        frame-number: frame-num,
        mapped: true
      }
    )
    
    (ok field-id)
  )
)

(define-public (update-template-metadata (template-id uint) (description (string-utf8 256)))
  (let
    (
      (template-data (unwrap! (map-get? templates { template-id: template-id }) err-not-found))
      (current-metadata (map-get? template-metadata { template-id: template-id }))
      (current-revision (default-to u0 (get revision current-metadata)))
    )
    (asserts! (is-eq tx-sender (get owner template-data)) err-unauthorized)
    
    (map-set template-metadata
      { template-id: template-id }
      {
        description: description,
        revision: (+ current-revision u1),
        last-updated: stacks-block-height
      }
    )
    
    (ok true)
  )
)

(define-public (deactivate-template (template-id uint))
  (let
    (
      (template-data (unwrap! (map-get? templates { template-id: template-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner template-data)) err-unauthorized)
    
    (map-set templates
      { template-id: template-id }
      (merge template-data { active: false })
    )
    
    (ok true)
  )
)

(define-public (update-template-dimensions (template-id uint) (new-width uint) (new-height uint))
  (let
    (
      (template-data (unwrap! (map-get? templates { template-id: template-id }) err-not-found))
      (new-coverage (calculate-surface-area new-width new-height))
    )
    (asserts! (is-eq tx-sender (get owner template-data)) err-unauthorized)
    (asserts! (validate-dimensions new-width new-height) err-invalid-dimensions)
    
    (map-set templates
      { template-id: template-id }
      (merge template-data { 
        width: new-width, 
        height: new-height,
        surface-coverage: new-coverage
      })
    )
    
    (ok true)
  )
)

;; title: paper-template-field-mapper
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

