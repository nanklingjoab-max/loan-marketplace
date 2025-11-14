;; Loan Marketplace Smart Contract
;; A decentralized P2P lending platform with collateralized loans

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-insufficient-collateral (err u104))
(define-constant err-already-funded (err u105))
(define-constant err-not-funded (err u106))
(define-constant err-already-repaid (err u107))
(define-constant err-not-defaulted (err u108))
(define-constant err-already-defaulted (err u109))
(define-constant err-loan-active (err u110))
(define-constant err-invalid-duration (err u111))
(define-constant err-invalid-interest (err u112))
(define-constant err-transfer-failed (err u113))
(define-constant err-collateral-claimed (err u114))
(define-constant err-repayment-withdrawn (err u115))

;; Minimum values for loan parameters
(define-constant min-loan-amount u1000000) ;; 1 STX in microSTX
(define-constant min-collateral-ratio u120) ;; 120% minimum collateralization
(define-constant max-interest-rate u10000) ;; 100% max interest (in basis points)
(define-constant min-duration u144) ;; ~1 day in blocks
(define-constant max-duration u52560) ;; ~365 days in blocks

;; Data variables
(define-data-var loan-nonce uint u0)

;; Loan status enumeration
(define-constant status-requested u1)
(define-constant status-active u2)
(define-constant status-repaid u3)
(define-constant status-defaulted u4)
(define-constant status-cancelled u5)

;; Data maps
(define-map loans
  uint
  {
    borrower: principal,
    lender: (optional principal),
    principal-amount: uint,
    collateral-amount: uint,
    interest-rate: uint, ;; basis points (e.g., 500 = 5%)
    duration-blocks: uint,
    funded-at-block: (optional uint),
    deadline-block: (optional uint),
    status: uint,
    total-repayment: uint,
    collateral-claimed: bool,
    repayment-withdrawn: bool
  }
)

;; Tracking user participation
(define-map borrower-loans principal (list 100 uint))
(define-map lender-loans principal (list 100 uint))

;; Read-only functions

(define-read-only (get-loan (loan-id uint))
  (map-get? loans loan-id)
)

(define-read-only (get-loan-count)
  (var-get loan-nonce)
)

(define-read-only (get-borrower-loans (borrower principal))
  (default-to (list) (map-get? borrower-loans borrower))
)

(define-read-only (get-lender-loans (lender principal))
  (default-to (list) (map-get? lender-loans lender))
)

(define-read-only (calculate-total-due (principal-amount uint) (interest-rate uint))
  (let
    (
      (interest (/ (* principal-amount interest-rate) u10000))
    )
    (+ principal-amount interest)
  )
)

(define-read-only (calculate-interest (principal-amount uint) (interest-rate uint))
  (/ (* principal-amount interest-rate) u10000)
)

(define-read-only (is-loan-defaulted (loan-id uint))
  (match (map-get? loans loan-id)
    loan
    (match (get deadline-block loan)
      deadline
      (and 
        (is-eq (get status loan) status-active)
        (>= stacks-block-height deadline)
      )
      false
    )
    false
  )
)

(define-read-only (get-loan-status (loan-id uint))
  (match (map-get? loans loan-id)
    loan (ok (get status loan))
    err-not-found
  )
)

(define-read-only (calculate-collateral-ratio (collateral uint) (principal uint))
  (if (is-eq principal u0)
    u0
    (/ (* collateral u100) principal)
  )
)

(define-read-only (is-sufficient-collateral (collateral uint) (principal uint))
  (>= (calculate-collateral-ratio collateral principal) min-collateral-ratio)
)

;; Private functions

(define-private (add-to-borrower-loans (borrower principal) (loan-id uint))
  (let
    (
      (current-loans (get-borrower-loans borrower))
    )
    (map-set borrower-loans borrower (unwrap-panic (as-max-len? (append current-loans loan-id) u100)))
  )
)

(define-private (add-to-lender-loans (lender principal) (loan-id uint))
  (let
    (
      (current-loans (get-lender-loans lender))
    )
    (map-set lender-loans lender (unwrap-panic (as-max-len? (append current-loans loan-id) u100)))
  )
)

;; Public functions

(define-public (request-loan 
    (principal-amount uint) 
    (collateral-amount uint) 
    (interest-rate uint) 
    (duration-blocks uint)
  )
  (let
    (
      (loan-id (+ (var-get loan-nonce) u1))
      (total-due (calculate-total-due principal-amount interest-rate))
    )
    ;; Validation
    (asserts! (>= principal-amount min-loan-amount) err-invalid-amount)
    (asserts! (>= collateral-amount principal-amount) err-insufficient-collateral)
    (asserts! (is-sufficient-collateral collateral-amount principal-amount) err-insufficient-collateral)
    (asserts! (<= interest-rate max-interest-rate) err-invalid-interest)
    (asserts! (>= duration-blocks min-duration) err-invalid-duration)
    (asserts! (<= duration-blocks max-duration) err-invalid-duration)
    
    ;; Transfer collateral from borrower to contract
    (try! (stx-transfer? collateral-amount tx-sender (as-contract tx-sender)))
    
    ;; Create loan record
    (map-set loans loan-id {
      borrower: tx-sender,
      lender: none,
      principal-amount: principal-amount,
      collateral-amount: collateral-amount,
      interest-rate: interest-rate,
      duration-blocks: duration-blocks,
      funded-at-block: none,
      deadline-block: none,
      status: status-requested,
      total-repayment: total-due,
      collateral-claimed: false,
      repayment-withdrawn: false
    })
    
    ;; Update nonce and tracking
    (var-set loan-nonce loan-id)
    (add-to-borrower-loans tx-sender loan-id)
    
    (ok loan-id)
  )
)

(define-public (fund-loan (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans loan-id) err-not-found))
      (borrower (get borrower loan))
      (principal-amount (get principal-amount loan))
      (deadline (+ stacks-block-height (get duration-blocks loan)))
    )
    ;; Validation
    (asserts! (is-eq (get status loan) status-requested) err-already-funded)
    (asserts! (is-none (get lender loan)) err-already-funded)
    (asserts! (not (is-eq tx-sender borrower)) err-unauthorized)
    
    ;; Transfer principal from lender to borrower
    (try! (stx-transfer? principal-amount tx-sender borrower))
    
    ;; Update loan record
    (map-set loans loan-id (merge loan {
      lender: (some tx-sender),
      funded-at-block: (some stacks-block-height),
      deadline-block: (some deadline),
      status: status-active
    }))
    
    ;; Track lender participation
    (add-to-lender-loans tx-sender loan-id)
    
    (ok true)
  )
)

(define-public (repay-loan (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans loan-id) err-not-found))
      (borrower (get borrower loan))
      (lender (unwrap! (get lender loan) err-not-funded))
      (total-repayment (get total-repayment loan))
      (collateral-amount (get collateral-amount loan))
    )
    ;; Validation
    (asserts! (is-eq tx-sender borrower) err-unauthorized)
    (asserts! (is-eq (get status loan) status-active) err-not-funded)
    (asserts! (not (is-loan-defaulted loan-id)) err-already-defaulted)
    
    ;; Transfer repayment from borrower to contract (held for lender withdrawal)
    (try! (stx-transfer? total-repayment tx-sender (as-contract tx-sender)))
    
    ;; Return collateral to borrower
    (try! (as-contract (stx-transfer? collateral-amount tx-sender borrower)))
    
    ;; Update loan status
    (map-set loans loan-id (merge loan {
      status: status-repaid
    }))
    
    (ok true)
  )
)

(define-public (withdraw-repayment (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans loan-id) err-not-found))
      (lender (unwrap! (get lender loan) err-not-funded))
      (total-repayment (get total-repayment loan))
    )
    ;; Validation
    (asserts! (is-eq tx-sender lender) err-unauthorized)
    (asserts! (is-eq (get status loan) status-repaid) err-not-funded)
    (asserts! (not (get repayment-withdrawn loan)) err-repayment-withdrawn)
    
    ;; Transfer repayment to lender
    (try! (as-contract (stx-transfer? total-repayment tx-sender lender)))
    
    ;; Mark repayment as withdrawn
    (map-set loans loan-id (merge loan {
      repayment-withdrawn: true
    }))
    
    (ok true)
  )
)

(define-public (claim-collateral (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans loan-id) err-not-found))
      (lender (unwrap! (get lender loan) err-not-funded))
      (collateral-amount (get collateral-amount loan))
    )
    ;; Validation
    (asserts! (is-eq tx-sender lender) err-unauthorized)
    (asserts! (is-eq (get status loan) status-active) err-not-funded)
    (asserts! (is-loan-defaulted loan-id) err-not-defaulted)
    (asserts! (not (get collateral-claimed loan)) err-collateral-claimed)
    
    ;; Transfer collateral to lender
    (try! (as-contract (stx-transfer? collateral-amount tx-sender lender)))
    
    ;; Update loan status
    (map-set loans loan-id (merge loan {
      status: status-defaulted,
      collateral-claimed: true
    }))
    
    (ok true)
  )
)

(define-public (cancel-loan-request (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans loan-id) err-not-found))
      (borrower (get borrower loan))
      (collateral-amount (get collateral-amount loan))
    )
    ;; Validation
    (asserts! (is-eq tx-sender borrower) err-unauthorized)
    (asserts! (is-eq (get status loan) status-requested) err-loan-active)
    (asserts! (is-none (get lender loan)) err-already-funded)
    
    ;; Return collateral to borrower
    (try! (as-contract (stx-transfer? collateral-amount tx-sender borrower)))
    
    ;; Update loan status
    (map-set loans loan-id (merge loan {
      status: status-cancelled
    }))
    
    (ok true)
  )
)

;; title: loan-marketplace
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

