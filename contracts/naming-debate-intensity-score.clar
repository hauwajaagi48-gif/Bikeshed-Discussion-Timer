;; Naming Debate Intensity Score Contract
;; Tracks the intensity and time spent on naming and terminology debates
;; Logs time arguing about tabs vs spaces while critical bugs remain unfixed

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-debate-id (err u101))
(define-constant err-invalid-comment-count (err u102))
(define-constant err-invalid-duration (err u103))
(define-constant err-debate-not-found (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-invalid-score (err u106))
(define-constant err-debate-already-closed (err u107))

;; Data Variables
(define-data-var debate-counter uint u0)
(define-data-var total-debates uint u0)
(define-data-var total-wasted-hours uint u0)
(define-data-var contract-enabled bool true)

;; Data Maps
(define-map debates
  { debate-id: uint }
  {
    pr-identifier: (string-ascii 100),
    comment-count: uint,
    hours-debated: uint,
    code-changes: uint,
    intensity-score: uint,
    started-at: uint,
    closed-at: (optional uint),
    team-id: (string-ascii 50),
    is-active: bool
  }
)

(define-map team-statistics
  { team-id: (string-ascii 50) }
  {
    total-debates: uint,
    total-hours-wasted: uint,
    total-comments: uint,
    average-intensity: uint,
    debates-this-month: uint
  }
)

(define-map debate-participants
  { debate-id: uint, participant: principal }
  { comment-count: uint, last-comment-time: uint }
)

;; Private Functions
(define-private (calculate-intensity-score (comment-count uint) (hours uint) (code-changes uint))
  (let
    (
      (comment-weight (* comment-count u10))
      (time-weight (* hours u5))
      (productivity-penalty (if (is-eq code-changes u0) u100 (/ u100 code-changes)))
    )
    (+ comment-weight (+ time-weight productivity-penalty))
  )
)

(define-private (is-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (update-team-stats (team-id (string-ascii 50)) (hours uint) (comments uint) (intensity uint))
  (let
    (
      (current-stats (default-to
        { total-debates: u0, total-hours-wasted: u0, total-comments: u0, average-intensity: u0, debates-this-month: u0 }
        (map-get? team-statistics { team-id: team-id })
      ))
      (new-total-debates (+ (get total-debates current-stats) u1))
      (new-total-hours (+ (get total-hours-wasted current-stats) hours))
      (new-total-comments (+ (get total-comments current-stats) comments))
      (new-avg-intensity (/ (+ (* (get average-intensity current-stats) (get total-debates current-stats)) intensity) new-total-debates))
    )
    (map-set team-statistics
      { team-id: team-id }
      {
        total-debates: new-total-debates,
        total-hours-wasted: new-total-hours,
        total-comments: new-total-comments,
        average-intensity: new-avg-intensity,
        debates-this-month: (+ (get debates-this-month current-stats) u1)
      }
    )
  )
)

;; Public Functions

;; Start a new naming debate
(define-public (start-debate (pr-id (string-ascii 100)) (team-id (string-ascii 50)))
  (let
    (
      (new-debate-id (+ (var-get debate-counter) u1))
      (current-time stacks-block-height)
    )
    (asserts! (var-get contract-enabled) err-unauthorized)
    (map-set debates
      { debate-id: new-debate-id }
      {
        pr-identifier: pr-id,
        comment-count: u0,
        hours-debated: u0,
        code-changes: u0,
        intensity-score: u0,
        started-at: current-time,
        closed-at: none,
        team-id: team-id,
        is-active: true
      }
    )
    (var-set debate-counter new-debate-id)
    (var-set total-debates (+ (var-get total-debates) u1))
    (ok new-debate-id)
  )
)

;; Add comments to an ongoing debate
(define-public (add-comments (debate-id uint) (new-comments uint))
  (let
    (
      (debate (unwrap! (map-get? debates { debate-id: debate-id }) err-debate-not-found))
    )
    (asserts! (get is-active debate) err-debate-already-closed)
    (asserts! (> new-comments u0) err-invalid-comment-count)
    (map-set debates
      { debate-id: debate-id }
      (merge debate { comment-count: (+ (get comment-count debate) new-comments) })
    )
    (ok true)
  )
)

;; Update hours spent debating
(define-public (update-debate-hours (debate-id uint) (hours uint))
  (let
    (
      (debate (unwrap! (map-get? debates { debate-id: debate-id }) err-debate-not-found))
    )
    (asserts! (get is-active debate) err-debate-already-closed)
    (asserts! (> hours u0) err-invalid-duration)
    (map-set debates
      { debate-id: debate-id }
      (merge debate { hours-debated: hours })
    )
    (ok true)
  )
)

;; Record code changes made during debate
(define-public (record-code-changes (debate-id uint) (changes uint))
  (let
    (
      (debate (unwrap! (map-get? debates { debate-id: debate-id }) err-debate-not-found))
    )
    (asserts! (get is-active debate) err-debate-already-closed)
    (map-set debates
      { debate-id: debate-id }
      (merge debate { code-changes: (+ (get code-changes debate) changes) })
    )
    (ok true)
  )
)

;; Close a debate and calculate final intensity score
(define-public (close-debate (debate-id uint))
  (let
    (
      (debate (unwrap! (map-get? debates { debate-id: debate-id }) err-debate-not-found))
      (final-score (calculate-intensity-score 
        (get comment-count debate)
        (get hours-debated debate)
        (get code-changes debate)
      ))
    )
    (asserts! (get is-active debate) err-debate-already-closed)
    (map-set debates
      { debate-id: debate-id }
      (merge debate {
        intensity-score: final-score,
        closed-at: (some stacks-block-height),
        is-active: false
      })
    )
    (update-team-stats 
      (get team-id debate)
      (get hours-debated debate)
      (get comment-count debate)
      final-score
    )
    (var-set total-wasted-hours (+ (var-get total-wasted-hours) (get hours-debated debate)))
    (ok final-score)
  )
)

;; Read-only functions

(define-read-only (get-debate (debate-id uint))
  (map-get? debates { debate-id: debate-id })
)

(define-read-only (get-team-stats (team-id (string-ascii 50)))
  (map-get? team-statistics { team-id: team-id })
)

(define-read-only (get-total-debates)
  (ok (var-get total-debates))
)

(define-read-only (get-total-wasted-hours)
  (ok (var-get total-wasted-hours))
)

(define-read-only (get-contract-enabled)
  (ok (var-get contract-enabled))
)

;; Admin functions

(define-public (toggle-contract)
  (begin
    (asserts! (is-owner) err-owner-only)
    (var-set contract-enabled (not (var-get contract-enabled)))
    (ok (var-get contract-enabled))
  )
)

(define-public (reset-monthly-stats (team-id (string-ascii 50)))
  (let
    (
      (current-stats (unwrap! (map-get? team-statistics { team-id: team-id }) err-invalid-debate-id))
    )
    (asserts! (is-owner) err-owner-only)
    (map-set team-statistics
      { team-id: team-id }
      (merge current-stats { debates-this-month: u0 })
    )
    (ok true)
  )
)

;; title: naming-debate-intensity-score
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

