;; Legal Aid Platform Smart Contract
;; A decentralized platform for micro-funding verified legal cases

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-case-not-verified (err u104))
(define-constant err-case-expired (err u105))
(define-constant err-case-already-funded (err u106))
(define-constant err-no-contribution (err u107))
(define-constant err-case-not-expired (err u108))
(define-constant err-invalid-status (err u109))
(define-constant err-already-initialized (err u110))
(define-constant err-not-initialized (err u111))
(define-constant err-invalid-deadline (err u112))
(define-constant err-case-inactive (err u113))
(define-constant err-funds-already-released (err u114))

(define-constant min-contribution u1000000) ;; 1 STX in micro-STX
(define-constant max-contribution u10000000000) ;; 10,000 STX in micro-STX

;; Data Variables
(define-data-var contract-admin principal contract-owner)
(define-data-var is-initialized bool false)
(define-data-var case-nonce uint u0)
(define-data-var total-cases-funded uint u0)
(define-data-var total-amount-raised uint u0)

;; Case status types
(define-constant status-pending u0)
(define-constant status-verified u1)
(define-constant status-active u2)
(define-constant status-funded u3)
(define-constant status-completed u4)
(define-constant status-expired u5)
(define-constant status-cancelled u6)

;; Data Maps
(define-map cases
  uint
  {
    case-id: uint,
    beneficiary: principal,
    title: (string-ascii 100),
    description: (string-utf8 500),
    funding-goal: uint,
    amount-raised: uint,
    deadline: uint,
    status: uint,
    verified: bool,
    created-at: uint,
    verified-at: (optional uint),
    completed-at: (optional uint),
    funds-released: bool
  }
)

(define-map contributions
  { case-id: uint, contributor: principal }
  { amount: uint, contributed-at: uint }
)

(define-map case-contributors
  uint
  { contributor-count: uint, total-contributed: uint }
)

(define-map verifiers
  principal
  { authorized: bool, verified-cases: uint, added-at: uint }
)

(define-map user-contributions
  principal
  { total-contributed: uint, cases-supported: uint }
)

(define-map milestones
  { case-id: uint, milestone-id: uint }
  { description: (string-utf8 300), created-at: uint, created-by: principal }
)

(define-map case-milestone-count
  uint
  uint
)

;; Private Functions
(define-private (is-contract-admin (caller principal))
  (is-eq caller (var-get contract-admin))
)

(define-private (is-authorized-verifier (caller principal))
  (default-to false (get authorized (map-get? verifiers caller)))
)

(define-private (get-current-block-height)
  stacks-block-height
)

(define-private (increment-case-nonce)
  (let ((current-nonce (var-get case-nonce)))
    (var-set case-nonce (+ current-nonce u1))
    current-nonce
  )
)

(define-private (update-case-status-internal (case-id uint) (new-status uint))
  (let (
    (case-data (unwrap! (map-get? cases case-id) err-not-found))
  )
    (ok (map-set cases case-id (merge case-data { status: new-status })))
  )
)

(define-private (calculate-funding-progress (amount-raised uint) (funding-goal uint))
  (if (is-eq funding-goal u0)
    u0
    (/ (* amount-raised u100) funding-goal)
  )
)

;; Read-Only Functions
(define-read-only (get-case-details (case-id uint))
  (ok (unwrap! (map-get? cases case-id) err-not-found))
)

(define-read-only (get-contribution (case-id uint) (contributor principal))
  (ok (map-get? contributions { case-id: case-id, contributor: contributor }))
)

(define-read-only (get-total-contributions (case-id uint))
  (ok (map-get? case-contributors case-id))
)

(define-read-only (is-verifier (address principal))
  (ok (is-authorized-verifier address))
)

(define-read-only (get-verifier-info (address principal))
  (ok (map-get? verifiers address))
)

(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-contributions user))
)

(define-read-only (get-contract-stats)
  (ok {
    total-cases: (var-get case-nonce),
    total-cases-funded: (var-get total-cases-funded),
    total-amount-raised: (var-get total-amount-raised),
    admin: (var-get contract-admin)
  })
)

(define-read-only (get-milestone (case-id uint) (milestone-id uint))
  (ok (map-get? milestones { case-id: case-id, milestone-id: milestone-id }))
)

(define-read-only (get-milestone-count (case-id uint))
  (ok (default-to u0 (map-get? case-milestone-count case-id)))
)

(define-read-only (check-case-expired (case-id uint))
  (let (
    (case-data (unwrap! (map-get? cases case-id) err-not-found))
    (current-height (get-current-block-height))
  )
    (ok (> current-height (get deadline case-data)))
  )
)

(define-read-only (get-funding-progress (case-id uint))
  (let (
    (case-data (unwrap! (map-get? cases case-id) err-not-found))
  )
    (ok (calculate-funding-progress (get amount-raised case-data) (get funding-goal case-data)))
  )
)

;; Public Functions - Administrative
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (var-get is-initialized)) err-already-initialized)
    (var-set is-initialized true)
    (ok true)
  )
)

(define-public (add-verifier (verifier-address principal))
  (begin
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-contract-admin tx-sender) err-owner-only)
    (ok (map-set verifiers verifier-address {
      authorized: true,
      verified-cases: u0,
      added-at: (get-current-block-height)
    }))
  )
)

(define-public (remove-verifier (verifier-address principal))
  (begin
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-contract-admin tx-sender) err-owner-only)
    (let (
      (verifier-data (unwrap! (map-get? verifiers verifier-address) err-not-found))
    )
      (ok (map-set verifiers verifier-address (merge verifier-data { authorized: false })))
    )
  )
)

(define-public (transfer-admin (new-admin principal))
  (begin
    (asserts! (is-contract-admin tx-sender) err-owner-only)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

;; Public Functions - Case Management
(define-public (register-case 
  (beneficiary principal)
  (title (string-ascii 100))
  (description (string-utf8 500))
  (funding-goal uint)
  (deadline uint)
)
  (let (
    (case-id (increment-case-nonce))
    (current-height (get-current-block-height))
  )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (> funding-goal u0) err-invalid-amount)
    (asserts! (> deadline current-height) err-invalid-deadline)
    (asserts! (>= funding-goal min-contribution) err-invalid-amount)
    
    (map-set cases case-id {
      case-id: case-id,
      beneficiary: beneficiary,
      title: title,
      description: description,
      funding-goal: funding-goal,
      amount-raised: u0,
      deadline: deadline,
      status: status-pending,
      verified: false,
      created-at: current-height,
      verified-at: none,
      completed-at: none,
      funds-released: false
    })
    
    (map-set case-contributors case-id {
      contributor-count: u0,
      total-contributed: u0
    })
    
    (map-set case-milestone-count case-id u0)
    
    (ok case-id)
  )
)

(define-public (verify-case (case-id uint))
  (let (
    (case-data (unwrap! (map-get? cases case-id) err-not-found))
    (verifier-data (unwrap! (map-get? verifiers tx-sender) err-unauthorized))
    (current-height (get-current-block-height))
  )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-authorized-verifier tx-sender) err-unauthorized)
    (asserts! (not (get verified case-data)) err-invalid-status)
    (asserts! (is-eq (get status case-data) status-pending) err-invalid-status)
    
    (map-set cases case-id (merge case-data {
      verified: true,
      status: status-active,
      verified-at: (some current-height)
    }))
    
    (map-set verifiers tx-sender (merge verifier-data {
      verified-cases: (+ (get verified-cases verifier-data) u1)
    }))
    
    (ok true)
  )
)

(define-public (update-case-status (case-id uint) (new-status uint))
  (let (
    (case-data (unwrap! (map-get? cases case-id) err-not-found))
  )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (or 
      (is-contract-admin tx-sender)
      (is-eq tx-sender (get beneficiary case-data))
    ) err-unauthorized)
    (asserts! (<= new-status status-cancelled) err-invalid-status)
    
    (update-case-status-internal case-id new-status)
  )
)

(define-public (add-milestone (case-id uint) (description (string-utf8 300)))
  (let (
    (case-data (unwrap! (map-get? cases case-id) err-not-found))
    (current-milestone-count (default-to u0 (map-get? case-milestone-count case-id)))
    (current-height (get-current-block-height))
  )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (or
      (is-eq tx-sender (get beneficiary case-data))
      (is-contract-admin tx-sender)
    ) err-unauthorized)
    
    (map-set milestones 
      { case-id: case-id, milestone-id: current-milestone-count }
      {
        description: description,
        created-at: current-height,
        created-by: tx-sender
      }
    )
    
    (map-set case-milestone-count case-id (+ current-milestone-count u1))
    
    (ok current-milestone-count)
  )
)

;; Public Functions - Funding
(define-public (contribute-to-case (case-id uint) (amount uint))
  (let (
    (case-data (unwrap! (map-get? cases case-id) err-not-found))
    (current-height (get-current-block-height))
    (existing-contribution (map-get? contributions { case-id: case-id, contributor: tx-sender }))
    (previous-amount (default-to u0 (get amount existing-contribution)))
    (case-stats (unwrap! (map-get? case-contributors case-id) err-not-found))
    (user-stats (default-to { total-contributed: u0, cases-supported: u0 } (map-get? user-contributions tx-sender)))
  )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (>= amount min-contribution) err-invalid-amount)
    (asserts! (<= amount max-contribution) err-invalid-amount)
    (asserts! (get verified case-data) err-case-not-verified)
    (asserts! (is-eq (get status case-data) status-active) err-case-inactive)
    (asserts! (<= current-height (get deadline case-data)) err-case-expired)
    (asserts! (< (get amount-raised case-data) (get funding-goal case-data)) err-case-already-funded)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (let (
      (new-amount-raised (+ (get amount-raised case-data) amount))
      (new-total-amount (+ previous-amount amount))
      (is-new-contributor (is-none existing-contribution))
    )
      (map-set cases case-id (merge case-data {
        amount-raised: new-amount-raised,
        status: (if (>= new-amount-raised (get funding-goal case-data)) status-funded status-active)
      }))
      
      (map-set contributions
        { case-id: case-id, contributor: tx-sender }
        { amount: new-total-amount, contributed-at: current-height }
      )
      
      (map-set case-contributors case-id {
        contributor-count: (if is-new-contributor 
          (+ (get contributor-count case-stats) u1)
          (get contributor-count case-stats)
        ),
        total-contributed: (+ (get total-contributed case-stats) amount)
      })
      
      (map-set user-contributions tx-sender {
        total-contributed: (+ (get total-contributed user-stats) amount),
        cases-supported: (if is-new-contributor
          (+ (get cases-supported user-stats) u1)
          (get cases-supported user-stats)
        )
      })
      
      (var-set total-amount-raised (+ (var-get total-amount-raised) amount))
      
      (if (>= new-amount-raised (get funding-goal case-data))
        (var-set total-cases-funded (+ (var-get total-cases-funded) u1))
        true
      )
      
      (ok true)
    )
  )
)

(define-public (withdraw-contribution (case-id uint))
  (let (
    (case-data (unwrap! (map-get? cases case-id) err-not-found))
    (contribution (unwrap! (map-get? contributions { case-id: case-id, contributor: tx-sender }) err-no-contribution))
    (current-height (get-current-block-height))
    (contribution-amount (get amount contribution))
  )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (> current-height (get deadline case-data)) err-case-not-expired)
    (asserts! (< (get amount-raised case-data) (get funding-goal case-data)) err-case-already-funded)
    (asserts! (not (get funds-released case-data)) err-funds-already-released)
    (asserts! (not (is-eq (get status case-data) status-completed)) err-invalid-status)
    
    (try! (as-contract (stx-transfer? contribution-amount tx-sender tx-sender)))
    
    (map-delete contributions { case-id: case-id, contributor: tx-sender })
    
    (map-set cases case-id (merge case-data {
      amount-raised: (- (get amount-raised case-data) contribution-amount),
      status: status-expired
    }))
    
    (ok true)
  )
)

(define-public (release-funds (case-id uint))
  (let (
    (case-data (unwrap! (map-get? cases case-id) err-not-found))
    (amount-to-release (get amount-raised case-data))
  )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (or
      (is-contract-admin tx-sender)
      (is-eq tx-sender (get beneficiary case-data))
    ) err-unauthorized)
    (asserts! (get verified case-data) err-case-not-verified)
    (asserts! (>= (get amount-raised case-data) (get funding-goal case-data)) err-invalid-status)
    (asserts! (not (get funds-released case-data)) err-funds-already-released)
    
    (try! (as-contract (stx-transfer? amount-to-release tx-sender (get beneficiary case-data))))
    
    (map-set cases case-id (merge case-data {
      funds-released: true,
      status: status-completed,
      completed-at: (some (get-current-block-height))
    }))
    
    (ok true)
  )
)

;; Initialize contract on deployment
(begin
  (var-set is-initialized false)
)

;; title: legal-aid-core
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

