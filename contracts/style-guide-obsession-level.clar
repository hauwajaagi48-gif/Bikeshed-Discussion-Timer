;; Style Guide Obsession Level Contract
;; Monitors time spent on code style and formatting configuration versus actual benefits
;; Tracks hours spent configuring Prettier versus actual time saved

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-invalid-session-id (err u201))
(define-constant err-invalid-hours (err u202))
(define-constant err-session-not-found (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-invalid-roi (err u205))
(define-constant err-session-already-closed (err u206))
(define-constant err-negative-value (err u207))

;; Data Variables
(define-data-var session-counter uint u0)
(define-data-var total-sessions uint u0)
(define-data-var total-config-hours uint u0)
(define-data-var total-saved-hours uint u0)
(define-data-var contract-active bool true)

;; Data Maps
(define-map configuration-sessions
  { session-id: uint }
  {
    tool-name: (string-ascii 50),
    hours-spent: uint,
    hours-saved: uint,
    team-size: uint,
    obsession-level: uint,
    roi-score: int,
    started-at: uint,
    completed-at: (optional uint),
    team-id: (string-ascii 50),
    is-active: bool,
    config-changes: uint
  }
)

(define-map team-obsession-metrics
  { team-id: (string-ascii 50) }
  {
    total-sessions: uint,
    total-hours-spent: uint,
    total-hours-saved: uint,
    average-obsession: uint,
    worst-roi: int,
    sessions-this-quarter: uint
  }
)

(define-map tool-statistics
  { tool-name: (string-ascii 50) }
  {
    times-configured: uint,
    total-hours-invested: uint,
    total-hours-returned: uint,
    average-roi: int
  }
)

;; Private Functions

(define-private (calculate-obsession-level (hours-spent uint) (hours-saved uint) (config-changes uint))
  (let
    (
      (time-ratio (if (is-eq hours-saved u0) hours-spent (/ hours-spent hours-saved)))
      (change-penalty (* config-changes u5))
    )
    (+ (* time-ratio u10) change-penalty)
  )
)

(define-private (calculate-roi (hours-spent uint) (hours-saved uint))
  (if (is-eq hours-spent u0)
    0
    (- (to-int hours-saved) (to-int hours-spent))
  )
)

(define-private (is-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (update-team-metrics (team-id (string-ascii 50)) (hours-spent uint) (hours-saved uint) (obsession uint) (roi int))
  (let
    (
      (current-metrics (default-to
        { total-sessions: u0, total-hours-spent: u0, total-hours-saved: u0, average-obsession: u0, worst-roi: 0, sessions-this-quarter: u0 }
        (map-get? team-obsession-metrics { team-id: team-id })
      ))
      (new-total-sessions (+ (get total-sessions current-metrics) u1))
      (new-total-spent (+ (get total-hours-spent current-metrics) hours-spent))
      (new-total-saved (+ (get total-hours-saved current-metrics) hours-saved))
      (new-avg-obsession (/ (+ (* (get average-obsession current-metrics) (get total-sessions current-metrics)) obsession) new-total-sessions))
      (new-worst-roi (if (< roi (get worst-roi current-metrics)) roi (get worst-roi current-metrics)))
    )
    (map-set team-obsession-metrics
      { team-id: team-id }
      {
        total-sessions: new-total-sessions,
        total-hours-spent: new-total-spent,
        total-hours-saved: new-total-saved,
        average-obsession: new-avg-obsession,
        worst-roi: new-worst-roi,
        sessions-this-quarter: (+ (get sessions-this-quarter current-metrics) u1)
      }
    )
  )
)

(define-private (update-tool-stats (tool-name (string-ascii 50)) (hours-spent uint) (hours-saved uint) (roi int))
  (let
    (
      (current-stats (default-to
        { times-configured: u0, total-hours-invested: u0, total-hours-returned: u0, average-roi: 0 }
        (map-get? tool-statistics { tool-name: tool-name })
      ))
      (new-times-configured (+ (get times-configured current-stats) u1))
      (new-hours-invested (+ (get total-hours-invested current-stats) hours-spent))
      (new-hours-returned (+ (get total-hours-returned current-stats) hours-saved))
      (new-avg-roi (/ (+ (* (get average-roi current-stats) (to-int (get times-configured current-stats))) roi) (to-int new-times-configured)))
    )
    (map-set tool-statistics
      { tool-name: tool-name }
      {
        times-configured: new-times-configured,
        total-hours-invested: new-hours-invested,
        total-hours-returned: new-hours-returned,
        average-roi: new-avg-roi
      }
    )
  )
)

;; Public Functions

;; Start a new configuration session
(define-public (start-config-session (tool-name (string-ascii 50)) (team-id (string-ascii 50)) (team-size uint))
  (let
    (
      (new-session-id (+ (var-get session-counter) u1))
      (current-time stacks-block-height)
    )
    (asserts! (var-get contract-active) err-unauthorized)
    (asserts! (> team-size u0) err-negative-value)
    (map-set configuration-sessions
      { session-id: new-session-id }
      {
        tool-name: tool-name,
        hours-spent: u0,
        hours-saved: u0,
        team-size: team-size,
        obsession-level: u0,
        roi-score: 0,
        started-at: current-time,
        completed-at: none,
        team-id: team-id,
        is-active: true,
        config-changes: u0
      }
    )
    (var-set session-counter new-session-id)
    (var-set total-sessions (+ (var-get total-sessions) u1))
    (ok new-session-id)
  )
)

;; Update hours spent on configuration
(define-public (update-hours-spent (session-id uint) (hours uint))
  (let
    (
      (session (unwrap! (map-get? configuration-sessions { session-id: session-id }) err-session-not-found))
    )
    (asserts! (get is-active session) err-session-already-closed)
    (asserts! (> hours u0) err-invalid-hours)
    (map-set configuration-sessions
      { session-id: session-id }
      (merge session { hours-spent: hours })
    )
    (ok true)
  )
)

;; Update hours saved through automation
(define-public (update-hours-saved (session-id uint) (hours uint))
  (let
    (
      (session (unwrap! (map-get? configuration-sessions { session-id: session-id }) err-session-not-found))
    )
    (asserts! (get is-active session) err-session-already-closed)
    (map-set configuration-sessions
      { session-id: session-id }
      (merge session { hours-saved: hours })
    )
    (ok true)
  )
)

;; Increment configuration changes count
(define-public (record-config-change (session-id uint))
  (let
    (
      (session (unwrap! (map-get? configuration-sessions { session-id: session-id }) err-session-not-found))
    )
    (asserts! (get is-active session) err-session-already-closed)
    (map-set configuration-sessions
      { session-id: session-id }
      (merge session { config-changes: (+ (get config-changes session) u1) })
    )
    (ok true)
  )
)

;; Complete a configuration session and calculate metrics
(define-public (complete-session (session-id uint))
  (let
    (
      (session (unwrap! (map-get? configuration-sessions { session-id: session-id }) err-session-not-found))
      (obsession (calculate-obsession-level
        (get hours-spent session)
        (get hours-saved session)
        (get config-changes session)
      ))
      (roi (calculate-roi (get hours-spent session) (get hours-saved session)))
    )
    (asserts! (get is-active session) err-session-already-closed)
    (map-set configuration-sessions
      { session-id: session-id }
      (merge session {
        obsession-level: obsession,
        roi-score: roi,
        completed-at: (some stacks-block-height),
        is-active: false
      })
    )
    (update-team-metrics
      (get team-id session)
      (get hours-spent session)
      (get hours-saved session)
      obsession
      roi
    )
    (update-tool-stats
      (get tool-name session)
      (get hours-spent session)
      (get hours-saved session)
      roi
    )
    (var-set total-config-hours (+ (var-get total-config-hours) (get hours-spent session)))
    (var-set total-saved-hours (+ (var-get total-saved-hours) (get hours-saved session)))
    (ok { obsession-level: obsession, roi-score: roi })
  )
)

;; Read-only functions

(define-read-only (get-session (session-id uint))
  (map-get? configuration-sessions { session-id: session-id })
)

(define-read-only (get-team-metrics (team-id (string-ascii 50)))
  (map-get? team-obsession-metrics { team-id: team-id })
)

(define-read-only (get-tool-stats (tool-name (string-ascii 50)))
  (map-get? tool-statistics { tool-name: tool-name })
)

(define-read-only (get-total-sessions)
  (ok (var-get total-sessions))
)

(define-read-only (get-total-config-hours)
  (ok (var-get total-config-hours))
)

(define-read-only (get-total-saved-hours)
  (ok (var-get total-saved-hours))
)

(define-read-only (get-global-roi)
  (ok (calculate-roi (var-get total-config-hours) (var-get total-saved-hours)))
)

(define-read-only (is-contract-active)
  (ok (var-get contract-active))
)

;; Admin functions

(define-public (toggle-contract)
  (begin
    (asserts! (is-owner) err-owner-only)
    (var-set contract-active (not (var-get contract-active)))
    (ok (var-get contract-active))
  )
)

(define-public (reset-quarterly-stats (team-id (string-ascii 50)))
  (let
    (
      (current-metrics (unwrap! (map-get? team-obsession-metrics { team-id: team-id }) err-invalid-session-id))
    )
    (asserts! (is-owner) err-owner-only)
    (map-set team-obsession-metrics
      { team-id: team-id }
      (merge current-metrics { sessions-this-quarter: u0 })
    )
    (ok true)
  )
)

;; title: style-guide-obsession-level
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

