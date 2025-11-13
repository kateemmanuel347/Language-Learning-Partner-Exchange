;; Language Learning Partner Exchange - Clarity Smart Contract
;; Features: User registration, partner matching, sessions, ratings, and statistics

;; Constants for error codes
(define-constant ERR-UNAUTHORIZED (err u1))
(define-constant ERR-NOT-FOUND (err u2))
(define-constant ERR-ALREADY-EXISTS (err u3))
(define-constant ERR-INVALID-INPUT (err u4))
(define-constant ERR-INACTIVE-ACCOUNT (err u5))

;; Data Variables
(define-data-var user-counter uint u0)
(define-data-var session-counter uint u0)

;; Maps for data storage
(define-map users 
  principal 
  {
    name: (string-ascii 50),
    native-language: (string-ascii 20),
    learning-languages: (list 5 (string-ascii 20)),
    proficiency: (list 5 uint),
    active: bool,
    joined-at: uint,
    total-sessions: uint,
    average-rating: uint
  }
)

(define-map partnerships 
  {user1: principal, user2: principal, language: (string-ascii 20)}
  {
    created-at: uint,
    active: bool
  }
)

(define-map sessions 
  uint
  {
    user1: principal,
    user2: principal,
    duration: uint,
    completed: bool,
    rating-user1: (optional uint),
    rating-user2: (optional uint),
    created-at: uint,
    completed-at: (optional uint)
  }
)

(define-map user-ratings principal (list 100 uint))

;; Public Functions

;; Register a new user
(define-public (register-user 
  (name (string-ascii 50))
  (native-lang (string-ascii 20))
  (learn-langs (list 5 (string-ascii 20)))
  (proficiencies (list 5 uint)))
  (let ((sender tx-sender))
    ;; Use is-none with map-get? instead of map-contains? (which doesn't exist in Clarity)
    (asserts! (is-none (map-get? users sender)) ERR-ALREADY-EXISTS)
    (asserts! (and (> (len name) u0) (> (len native-lang) u0)) ERR-INVALID-INPUT)
    ;; use is-eq instead of = for length comparison
    (asserts! (is-eq (len learn-langs) (len proficiencies)) ERR-INVALID-INPUT)
    (map-set users sender {
      name: name,
      native-language: native-lang,
      learning-languages: learn-langs,
      proficiency: proficiencies,
      active: true,
      joined-at: block-height,
      total-sessions: u0,
      average-rating: u0
    })
    (ok true)
  )
)

;; Deactivate account
(define-public (deactivate-account)
  (let ((user (map-get? users tx-sender)))
    (match user
      user-data (begin
        (map-set users tx-sender (merge user-data { active: false }))
        (ok true)
      )
      ERR-NOT-FOUND
    )
  )
)

;; Create partnership between two users
(define-public (create-partnership (partner principal) (language (string-ascii 20)))
  (let (
    (user1-data (map-get? users tx-sender))
    (user2-data (map-get? users partner))
  )
    (asserts! (is-some user1-data) ERR-NOT-FOUND)
    (asserts! (is-some user2-data) ERR-NOT-FOUND)
    (asserts! (not (is-eq tx-sender partner)) ERR-INVALID-INPUT)
    (map-set partnerships 
      {user1: tx-sender, user2: partner, language: language}
      {
        created-at: block-height,
        active: true
      }
    )
    (ok true)
  )
)

;; Schedule learning session
(define-public (schedule-session (partner principal) (duration uint))
  (let ((sid (+ (var-get session-counter) u1)))
    ;; Use is-some with map-get? instead of map-contains?
    (asserts! (is-some (map-get? users partner)) ERR-NOT-FOUND)
    (asserts! (> duration u0) ERR-INVALID-INPUT)
    (var-set session-counter sid)
    (map-set sessions sid {
      user1: tx-sender,
      user2: partner,
      duration: duration,
      completed: false,
      rating-user1: none,
      rating-user2: none,
      created-at: block-height,
      completed-at: none
    })
    (ok sid)
  )
)

;; Complete session with rating
(define-public (complete-session (session-id uint) (rating uint))
  (let ((session (map-get? sessions session-id)))
    (asserts! (is-some session) ERR-NOT-FOUND)
    (asserts! (and (>= rating u1) (<= rating u5)) ERR-INVALID-INPUT)
    (let ((session-data (unwrap! session ERR-NOT-FOUND)))
      ;; use is-eq instead of = for principal comparison
      (asserts! (or (is-eq tx-sender (get user1 session-data)) (is-eq tx-sender (get user2 session-data))) ERR-UNAUTHORIZED)
      (if (is-eq tx-sender (get user1 session-data))
        (map-set sessions session-id (merge session-data { rating-user1: (some rating), completed-at: (some block-height) }))
        (map-set sessions session-id (merge session-data { rating-user2: (some rating), completed-at: (some block-height) }))
      )
      (ok true)
    )
  )
)

;; Get user profile (read-only)
(define-read-only (get-user-profile (user principal))
  (map-get? users user)
)

;; Get session details (read-only)
(define-read-only (get-session (session-id uint))
  (map-get? sessions session-id)
)

;; Get user statistics (read-only)
(define-read-only (get-user-stats (user principal))
  (let ((user-data (map-get? users user)))
    (match user-data
      data (ok {
        total-sessions: (get total-sessions data),
        average-rating: (get average-rating data),
        active: (get active data)
      })
      (err u404)
    )
  )
)

;; Check if user is active (read-only)
(define-read-only (is-user-active (user principal))
  (let ((user-data (map-get? users user)))
    (match user-data
      data (ok (get active data))
      (err u404)
    )
  )
)
