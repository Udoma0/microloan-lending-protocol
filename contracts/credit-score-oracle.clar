;; Credit Score Oracle Contract
;; Calculates and updates decentralized credit ratings for borrowers based on repayment history

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-invalid-score (err u203))
(define-constant err-invalid-params (err u204))
(define-constant err-already-exists (err u205))

;; Credit score ranges
(define-constant min-credit-score u300)
(define-constant max-credit-score u850)
(define-constant default-credit-score u500)

;; Score adjustment constants
(define-constant on-time-payment-bonus u10)
(define-constant late-payment-penalty u15)
(define-constant default-penalty u50)
(define-constant full-repayment-bonus u25)

;; Data Variables
(define-data-var total-borrowers uint u0)
(define-data-var oracle-active bool true)
(define-data-var minimum-history-for-score uint u3)

;; Data Maps
(define-map credit-scores
  principal
  {
    score: uint,
    last-updated: uint,
    total-loans: uint,
    repaid-loans: uint,
    defaulted-loans: uint,
    on-time-payments: uint,
    late-payments: uint,
    total-borrowed: uint,
    total-repaid: uint
  }
)

(define-map credit-history
  { borrower: principal, record-id: uint }
  {
    event-type: (string-ascii 20),
    loan-amount: uint,
    impact: int,
    block-height: uint,
    notes: (string-ascii 100)
  }
)

(define-map credit-history-count
  principal
  uint
)

(define-map authorized-reporters
  principal
  bool
)

(define-map borrower-risk-tier
  principal
  (string-ascii 20)
)

;; Read-only functions

(define-read-only (get-credit-score (borrower principal))
  (map-get? credit-scores borrower)
)

(define-read-only (get-credit-history (borrower principal) (record-id uint))
  (map-get? credit-history { borrower: borrower, record-id: record-id })
)

(define-read-only (get-credit-history-count (borrower principal))
  (default-to u0 (map-get? credit-history-count borrower))
)

(define-read-only (is-authorized-reporter (reporter principal))
  (default-to false (map-get? authorized-reporters reporter))
)

(define-read-only (get-risk-tier (borrower principal))
  (map-get? borrower-risk-tier borrower)
)

(define-read-only (get-total-borrowers)
  (var-get total-borrowers)
)

(define-read-only (is-oracle-active)
  (var-get oracle-active)
)

(define-read-only (calculate-risk-tier (score uint))
  (ok 
    (if (>= score u750)
      "excellent"
      (if (>= score u650)
        "good"
        (if (>= score u550)
          "fair"
          (if (>= score u450)
            "poor"
            "high-risk"
          )
        )
      )
    )
  )
)

(define-read-only (calculate-repayment-rate (borrower principal))
  (let
    (
      (credit-data (unwrap! (map-get? credit-scores borrower) err-not-found))
      (total (get total-loans credit-data))
      (repaid (get repaid-loans credit-data))
    )
    (ok 
      (if (> total u0)
        (/ (* repaid u100) total)
        u0
      )
    )
  )
)

(define-read-only (get-borrower-stats (borrower principal))
  (let
    (
      (credit-data (unwrap! (map-get? credit-scores borrower) err-not-found))
    )
    (ok {
      score: (get score credit-data),
      total-loans: (get total-loans credit-data),
      repaid-loans: (get repaid-loans credit-data),
      defaulted-loans: (get defaulted-loans credit-data),
      repayment-rate: (unwrap-panic (calculate-repayment-rate borrower)),
      risk-tier: (unwrap-panic (calculate-risk-tier (get score credit-data)))
    })
  )
)

;; Private functions

(define-private (cap-score (score int))
  (if (< score (to-int min-credit-score))
    min-credit-score
    (if (> score (to-int max-credit-score))
      max-credit-score
      (to-uint score)
    )
  )
)

(define-private (record-credit-event 
  (borrower principal)
  (event-type (string-ascii 20))
  (loan-amount uint)
  (impact int)
  (notes (string-ascii 100))
)
  (let
    (
      (record-id (get-credit-history-count borrower))
    )
    (map-set credit-history
      { borrower: borrower, record-id: record-id }
      {
        event-type: event-type,
        loan-amount: loan-amount,
        impact: impact,
        block-height: stacks-block-height,
        notes: notes
      }
    )
    (map-set credit-history-count borrower (+ record-id u1))
    (ok true)
  )
)

;; Public functions

(define-public (initialize-borrower (borrower principal))
  (begin
    (asserts! (is-none (map-get? credit-scores borrower)) err-already-exists)
    
    (map-set credit-scores borrower {
      score: default-credit-score,
      last-updated: stacks-block-height,
      total-loans: u0,
      repaid-loans: u0,
      defaulted-loans: u0,
      on-time-payments: u0,
      late-payments: u0,
      total-borrowed: u0,
      total-repaid: u0
    })
    
    (map-set borrower-risk-tier borrower "fair")
    (map-set credit-history-count borrower u0)
    (var-set total-borrowers (+ (var-get total-borrowers) u1))
    
    (unwrap! (record-credit-event borrower "initialization" u0 0 "Account created") err-invalid-params)
    (ok true)
  )
)

(define-public (record-loan-issued (borrower principal) (loan-amount uint))
  (let
    (
      (credit-data (unwrap! (map-get? credit-scores borrower) err-not-found))
    )
    (asserts! 
      (or (is-eq tx-sender contract-owner) (is-authorized-reporter tx-sender))
      err-unauthorized
    )
    
    (map-set credit-scores borrower (merge credit-data {
      total-loans: (+ (get total-loans credit-data) u1),
      total-borrowed: (+ (get total-borrowed credit-data) loan-amount),
      last-updated: stacks-block-height
    }))
    
    (unwrap! (record-credit-event borrower "loan-issued" loan-amount 0 "New loan issued") err-invalid-params)
    (ok true)
  )
)

(define-public (record-on-time-payment (borrower principal) (payment-amount uint))
  (let
    (
      (credit-data (unwrap! (map-get? credit-scores borrower) err-not-found))
      (current-score (get score credit-data))
      (new-score (cap-score (+ (to-int current-score) (to-int on-time-payment-bonus))))
    )
    (asserts! 
      (or (is-eq tx-sender contract-owner) (is-authorized-reporter tx-sender))
      err-unauthorized
    )
    
    (map-set credit-scores borrower (merge credit-data {
      score: new-score,
      on-time-payments: (+ (get on-time-payments credit-data) u1),
      total-repaid: (+ (get total-repaid credit-data) payment-amount),
      last-updated: stacks-block-height
    }))
    
    (let
      (
        (risk-tier (unwrap-panic (calculate-risk-tier new-score)))
      )
      (map-set borrower-risk-tier borrower risk-tier)
    )
    
    (unwrap! (record-credit-event 
      borrower 
      "on-time-payment" 
      payment-amount 
      (to-int on-time-payment-bonus)
      "Payment made on time"
    ) err-invalid-params)
    (ok true)
  )
)

(define-public (record-late-payment (borrower principal) (payment-amount uint))
  (let
    (
      (credit-data (unwrap! (map-get? credit-scores borrower) err-not-found))
      (current-score (get score credit-data))
      (new-score (cap-score (- (to-int current-score) (to-int late-payment-penalty))))
    )
    (asserts! 
      (or (is-eq tx-sender contract-owner) (is-authorized-reporter tx-sender))
      err-unauthorized
    )
    
    (map-set credit-scores borrower (merge credit-data {
      score: new-score,
      late-payments: (+ (get late-payments credit-data) u1),
      total-repaid: (+ (get total-repaid credit-data) payment-amount),
      last-updated: stacks-block-height
    }))
    
    (let
      (
        (risk-tier (unwrap-panic (calculate-risk-tier new-score)))
      )
      (map-set borrower-risk-tier borrower risk-tier)
    )
    
    (unwrap! (record-credit-event 
      borrower 
      "late-payment" 
      payment-amount 
      (- 0 (to-int late-payment-penalty))
      "Payment made late"
    ) err-invalid-params)
    (ok true)
  )
)

(define-public (record-full-repayment (borrower principal) (loan-amount uint))
  (let
    (
      (credit-data (unwrap! (map-get? credit-scores borrower) err-not-found))
      (current-score (get score credit-data))
      (new-score (cap-score (+ (to-int current-score) (to-int full-repayment-bonus))))
    )
    (asserts! 
      (or (is-eq tx-sender contract-owner) (is-authorized-reporter tx-sender))
      err-unauthorized
    )
    
    (map-set credit-scores borrower (merge credit-data {
      score: new-score,
      repaid-loans: (+ (get repaid-loans credit-data) u1),
      last-updated: stacks-block-height
    }))
    
    (let
      (
        (risk-tier (unwrap-panic (calculate-risk-tier new-score)))
      )
      (map-set borrower-risk-tier borrower risk-tier)
    )
    
    (unwrap! (record-credit-event 
      borrower 
      "full-repayment" 
      loan-amount 
      (to-int full-repayment-bonus)
      "Loan fully repaid"
    ) err-invalid-params)
    (ok true)
  )
)

(define-public (record-default (borrower principal) (loan-amount uint))
  (let
    (
      (credit-data (unwrap! (map-get? credit-scores borrower) err-not-found))
      (current-score (get score credit-data))
      (new-score (cap-score (- (to-int current-score) (to-int default-penalty))))
    )
    (asserts! 
      (or (is-eq tx-sender contract-owner) (is-authorized-reporter tx-sender))
      err-unauthorized
    )
    
    (map-set credit-scores borrower (merge credit-data {
      score: new-score,
      defaulted-loans: (+ (get defaulted-loans credit-data) u1),
      last-updated: stacks-block-height
    }))
    
    (let
      (
        (risk-tier (unwrap-panic (calculate-risk-tier new-score)))
      )
      (map-set borrower-risk-tier borrower risk-tier)
    )
    
    (unwrap! (record-credit-event 
      borrower 
      "default" 
      loan-amount 
      (- 0 (to-int default-penalty))
      "Loan defaulted"
    ) err-invalid-params)
    (ok true)
  )
)

(define-public (add-authorized-reporter (reporter principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-reporters reporter true)
    (ok true)
  )
)

(define-public (remove-authorized-reporter (reporter principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-reporters reporter false)
    (ok true)
  )
)

(define-public (set-oracle-active (active bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set oracle-active active)
    (ok true)
  )
)

(define-public (set-minimum-history (min-history uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= min-history u20) err-invalid-params)
    (var-set minimum-history-for-score min-history)
    (ok true)
  )
)

;; title: credit-score-oracle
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

