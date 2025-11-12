;; Mystery Cable Ancestry Tracer
;; Tracks unaffiliated USB cables back to their extinct devices
;; Solving the age-old mystery: "Where did this cable come from?"

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-cable-exists (err u101))
(define-constant err-cable-not-found (err u102))
(define-constant err-device-not-found (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-already-linked (err u106))

;; Data Variables
(define-data-var cable-count uint u0)
(define-data-var device-count uint u0)
(define-data-var total-discoveries uint u0)

;; Data Maps
(define-map cables
  { cable-id: (string-ascii 50) }
  {
    description: (string-utf8 256),
    discoverer: principal,
    discovery-block: uint,
    device-linked: (optional (string-ascii 50)),
    status: (string-ascii 20),
    cable-type: (string-ascii 30),
    condition: (string-ascii 20)
  }
)

(define-map extinct-devices
  { device-id: (string-ascii 50) }
  {
    device-name: (string-utf8 256),
    manufacturer: (string-ascii 100),
    extinction-year: uint,
    cable-type-required: (string-ascii 30),
    rarity-score: uint
  }
)

(define-map cable-device-links
  { cable-id: (string-ascii 50) }
  { device-id: (string-ascii 50), link-confidence: uint }
)

(define-map user-discoveries
  { user: principal }
  { discovery-count: uint, reputation-score: uint }
)

(define-map cable-history
  { cable-id: (string-ascii 50), entry-id: uint }
  { action: (string-ascii 50), timestamp: uint, actor: principal }
)

;; Read-only functions
(define-read-only (get-cable-info (cable-id (string-ascii 50)))
  (ok (map-get? cables { cable-id: cable-id }))
)

(define-read-only (get-device-info (device-id (string-ascii 50)))
  (ok (map-get? extinct-devices { device-id: device-id }))
)

(define-read-only (get-cable-link (cable-id (string-ascii 50)))
  (ok (map-get? cable-device-links { cable-id: cable-id }))
)

(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-discoveries { user: user }))
)

(define-read-only (get-cable-count)
  (ok (var-get cable-count))
)

(define-read-only (get-device-count)
  (ok (var-get device-count))
)

(define-read-only (get-total-discoveries)
  (ok (var-get total-discoveries))
)

(define-read-only (is-cable-registered (cable-id (string-ascii 50)))
  (ok (is-some (map-get? cables { cable-id: cable-id })))
)

(define-read-only (is-device-registered (device-id (string-ascii 50)))
  (ok (is-some (map-get? extinct-devices { device-id: device-id })))
)

;; Public functions
(define-public (register-cable 
    (cable-id (string-ascii 50))
    (description (string-utf8 256))
    (cable-type (string-ascii 30))
    (condition (string-ascii 20))
  )
  (let
    (
      (cable-exists (is-some (map-get? cables { cable-id: cable-id })))
      (current-count (var-get cable-count))
      (user-stats (default-to { discovery-count: u0, reputation-score: u0 } 
                               (map-get? user-discoveries { user: tx-sender })))
    )
    (asserts! (not cable-exists) err-cable-exists)
    (asserts! (> (len cable-id) u0) err-invalid-input)
    (asserts! (> (len description) u0) err-invalid-input)
    
    (map-set cables
      { cable-id: cable-id }
      {
        description: description,
        discoverer: tx-sender,
        discovery-block: stacks-block-height,
        device-linked: none,
        status: "unlinked",
        cable-type: cable-type,
        condition: condition
      }
    )
    
    (map-set user-discoveries
      { user: tx-sender }
      { 
        discovery-count: (+ (get discovery-count user-stats) u1),
        reputation-score: (+ (get reputation-score user-stats) u10)
      }
    )
    
    (var-set cable-count (+ current-count u1))
    (var-set total-discoveries (+ (var-get total-discoveries) u1))
    
    (ok true)
  )
)

(define-public (register-extinct-device
    (device-id (string-ascii 50))
    (device-name (string-utf8 256))
    (manufacturer (string-ascii 100))
    (extinction-year uint)
    (cable-type-required (string-ascii 30))
    (rarity-score uint)
  )
  (let
    (
      (device-exists (is-some (map-get? extinct-devices { device-id: device-id })))
      (current-count (var-get device-count))
    )
    (asserts! (not device-exists) err-device-not-found)
    (asserts! (> (len device-id) u0) err-invalid-input)
    (asserts! (> extinction-year u1900) err-invalid-input)
    (asserts! (<= rarity-score u100) err-invalid-input)
    
    (map-set extinct-devices
      { device-id: device-id }
      {
        device-name: device-name,
        manufacturer: manufacturer,
        extinction-year: extinction-year,
        cable-type-required: cable-type-required,
        rarity-score: rarity-score
      }
    )
    
    (var-set device-count (+ current-count u1))
    (ok true)
  )
)

(define-public (link-cable-to-device
    (cable-id (string-ascii 50))
    (device-id (string-ascii 50))
    (confidence uint)
  )
  (let
    (
      (cable-data (unwrap! (map-get? cables { cable-id: cable-id }) err-cable-not-found))
      (device-data (unwrap! (map-get? extinct-devices { device-id: device-id }) err-device-not-found))
      (is-discoverer (is-eq tx-sender (get discoverer cable-data)))
      (user-stats (default-to { discovery-count: u0, reputation-score: u0 } 
                               (map-get? user-discoveries { user: tx-sender })))
    )
    (asserts! is-discoverer err-unauthorized)
    (asserts! (is-none (get device-linked cable-data)) err-already-linked)
    (asserts! (<= confidence u100) err-invalid-input)
    
    (map-set cables
      { cable-id: cable-id }
      (merge cable-data { 
        device-linked: (some device-id),
        status: "linked"
      })
    )
    
    (map-set cable-device-links
      { cable-id: cable-id }
      { device-id: device-id, link-confidence: confidence }
    )
    
    (map-set user-discoveries
      { user: tx-sender }
      { 
        discovery-count: (get discovery-count user-stats),
        reputation-score: (+ (get reputation-score user-stats) u25)
      }
    )
    
    (ok true)
  )
)

(define-public (update-cable-status
    (cable-id (string-ascii 50))
    (new-status (string-ascii 20))
  )
  (let
    (
      (cable-data (unwrap! (map-get? cables { cable-id: cable-id }) err-cable-not-found))
      (is-discoverer (is-eq tx-sender (get discoverer cable-data)))
    )
    (asserts! is-discoverer err-unauthorized)
    
    (map-set cables
      { cable-id: cable-id }
      (merge cable-data { status: new-status })
    )
    
    (ok true)
  )
)

(define-public (update-link-confidence
    (cable-id (string-ascii 50))
    (new-confidence uint)
  )
  (let
    (
      (cable-data (unwrap! (map-get? cables { cable-id: cable-id }) err-cable-not-found))
      (link-data (unwrap! (map-get? cable-device-links { cable-id: cable-id }) err-device-not-found))
      (is-discoverer (is-eq tx-sender (get discoverer cable-data)))
    )
    (asserts! is-discoverer err-unauthorized)
    (asserts! (<= new-confidence u100) err-invalid-input)
    
    (map-set cable-device-links
      { cable-id: cable-id }
      (merge link-data { link-confidence: new-confidence })
    )
    
    (ok true)
  )
)

;; title: mystery-cable-ancestry-tracer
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

