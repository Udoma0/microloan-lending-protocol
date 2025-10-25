;; Loan Vault Contract
;; Manages loan issuance, repayment schedules, and default tracking with transparent on-chain accounting

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-loan-active (err u106))
(define-constant err-loan-defaulted (err u107))
(define-constant err-invalid-params (err u108))
(define-constant err-repayment-exceeded (err u109))

;; Data Variables
(define-data-var loan-nonce uint u0)
(define-data-var total-loans-issued uint u0)
(define-data-var total-loans-repaid uint u0)
(define-data-var total-defaults uint u0)
(define-data-var platform-fee-rate uint u250) ;; 2.5% in basis points

;; Data Maps
(define-map loans
  uint
  {
    borrower: principal,
    lender: principal,
    principal-amount: uint,
    interest-rate: uint,
    term-length: uint,
    amount-repaid: uint,
    start-block: uint,
    due-block: uint,
    is-active: bool,
    is-defaulted: bool,
    is-fully-repaid: bool
  }
)

(define-map loan-payments
  { loan-id: uint, payment-id: uint }
  {
    amount: uint,
    block-height: uint,
    payment-type: (string-ascii 20)
  }
)

(define-map payment-count
  uint
  uint
)

(define-map user-loan-count
  principal
  uint
)

(define-map user-active-loans
  { user: principal, index: uint }
  uint
)

(define-map lender-funds
  principal
  uint
)

;; Read-only functions

(define-read-only (get-loan (loan-id uint))
  (map-get? loans loan-id)
)

(define-read-only (get-loan-payment (loan-id uint) (payment-id uint))
  (map-get? loan-payments { loan-id: loan-id, payment-id: payment-id })
)

(define-read-only (get-payment-count (loan-id uint))
  (default-to u0 (map-get? payment-count loan-id))
)

(define-read-only (get-user-loan-count (user principal))
  (default-to u0 (map-get? user-loan-count user))
)

(define-read-only (get-user-active-loan (user principal) (index uint))
  (map-get? user-active-loans { user: user, index: index })
)

(define-read-only (get-lender-funds (lender principal))
  (default-to u0 (map-get? lender-funds lender))
)

(define-read-only (get-total-loans-issued)
  (var-get total-loans-issued)
)

(define-read-only (get-total-loans-repaid)
  (var-get total-loans-repaid)
)

(define-read-only (get-total-defaults)
  (var-get total-defaults)
)

(define-read-only (get-platform-fee-rate)
  (var-get platform-fee-rate)
)

(define-read-only (calculate-total-due (loan-id uint))
  (let
    (
      (loan-data (unwrap! (map-get? loans loan-id) err-not-found))
      (principal-amt (get principal-amount loan-data))
      (interest (/ (* principal-amt (get interest-rate loan-data)) u10000))
    )
    (ok (+ principal-amt interest))
  )
)

(define-read-only (calculate-remaining-balance (loan-id uint))
  (let
    (
      (loan-data (unwrap! (map-get? loans loan-id) err-not-found))
      (total-due (unwrap-panic (calculate-total-due loan-id)))
      (repaid (get amount-repaid loan-data))
    )
    (ok (if (> total-due repaid) (- total-due repaid) u0))
  )
)

(define-read-only (is-loan-overdue (loan-id uint))
  (let
    (
      (loan-data (unwrap! (map-get? loans loan-id) err-not-found))
    )
    (ok (and 
      (get is-active loan-data)
      (> stacks-block-height (get due-block loan-data))
      (not (get is-fully-repaid loan-data))
    ))
  )
)

;; Public functions

(define-public (deposit-lender-funds (amount uint))
  (let
    (
      (current-balance (get-lender-funds tx-sender))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set lender-funds tx-sender (+ current-balance amount))
    (ok true)
  )
)

(define-public (withdraw-lender-funds (amount uint))
  (let
    (
      (current-balance (get-lender-funds tx-sender))
    )
    (asserts! (>= current-balance amount) err-insufficient-funds)
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (map-set lender-funds tx-sender (- current-balance amount))
    (ok true)
  )
)

(define-public (issue-loan 
  (borrower principal)
  (principal-amount uint)
  (interest-rate uint)
  (term-length uint)
)
  (let
    (
      (loan-id (var-get loan-nonce))
      (lender tx-sender)
      (lender-balance (get-lender-funds lender))
      (start-block stacks-block-height)
      (due-block (+ stacks-block-height term-length))
      (user-loan-idx (get-user-loan-count borrower))
    )
    (asserts! (> principal-amount u0) err-invalid-amount)
    (asserts! (> term-length u0) err-invalid-params)
    (asserts! (<= interest-rate u5000) err-invalid-params) ;; Max 50% interest
    (asserts! (>= lender-balance principal-amount) err-insufficient-funds)
    
    ;; Transfer funds from lender to borrower
    (try! (as-contract (stx-transfer? principal-amount tx-sender borrower)))
    
    ;; Update lender balance
    (map-set lender-funds lender (- lender-balance principal-amount))
    
    ;; Create loan record
    (map-set loans loan-id {
      borrower: borrower,
      lender: lender,
      principal-amount: principal-amount,
      interest-rate: interest-rate,
      term-length: term-length,
      amount-repaid: u0,
      start-block: start-block,
      due-block: due-block,
      is-active: true,
      is-defaulted: false,
      is-fully-repaid: false
    })
    
    ;; Update counters
    (map-set user-loan-count borrower (+ user-loan-idx u1))
    (map-set user-active-loans { user: borrower, index: user-loan-idx } loan-id)
    (map-set payment-count loan-id u0)
    (var-set loan-nonce (+ loan-id u1))
    (var-set total-loans-issued (+ (var-get total-loans-issued) u1))
    
    (ok loan-id)
  )
)

(define-public (make-repayment (loan-id uint) (amount uint))
  (let
    (
      (loan-data (unwrap! (map-get? loans loan-id) err-not-found))
      (remaining (unwrap! (calculate-remaining-balance loan-id) err-not-found))
      (payment-id (get-payment-count loan-id))
      (new-amount-repaid (+ (get amount-repaid loan-data) amount))
      (total-due (unwrap-panic (calculate-total-due loan-id)))
    )
    (asserts! (is-eq tx-sender (get borrower loan-data)) err-unauthorized)
    (asserts! (get is-active loan-data) err-loan-active)
    (asserts! (not (get is-defaulted loan-data)) err-loan-defaulted)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount remaining) err-repayment-exceeded)
    
    ;; Transfer repayment to lender
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (let
      (
        (lender-balance (get-lender-funds (get lender loan-data)))
      )
      (map-set lender-funds (get lender loan-data) (+ lender-balance amount))
    )
    
    ;; Record payment
    (map-set loan-payments 
      { loan-id: loan-id, payment-id: payment-id }
      {
        amount: amount,
        block-height: stacks-block-height,
        payment-type: "repayment"
      }
    )
    (map-set payment-count loan-id (+ payment-id u1))
    
    ;; Update loan status
    (let
      (
        (is-fully-repaid (>= new-amount-repaid total-due))
      )
      (map-set loans loan-id (merge loan-data {
        amount-repaid: new-amount-repaid,
        is-fully-repaid: is-fully-repaid,
        is-active: (not is-fully-repaid)
      }))
      
      (if is-fully-repaid
        (var-set total-loans-repaid (+ (var-get total-loans-repaid) u1))
        true
      )
    )
    
    (ok true)
  )
)

(define-public (mark-loan-defaulted (loan-id uint))
  (let
    (
      (loan-data (unwrap! (map-get? loans loan-id) err-not-found))
    )
    (asserts! (or 
      (is-eq tx-sender (get lender loan-data))
      (is-eq tx-sender contract-owner)
    ) err-unauthorized)
    (asserts! (get is-active loan-data) err-loan-active)
    (asserts! (> stacks-block-height (get due-block loan-data)) err-invalid-params)
    (asserts! (not (get is-fully-repaid loan-data)) err-invalid-params)
    
    (map-set loans loan-id (merge loan-data {
      is-defaulted: true,
      is-active: false
    }))
    
    (var-set total-defaults (+ (var-get total-defaults) u1))
    (ok true)
  )
)

(define-public (set-platform-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-rate u1000) err-invalid-params) ;; Max 10%
    (var-set platform-fee-rate new-rate)
    (ok true)
  )
)

;; title: loan-vault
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

