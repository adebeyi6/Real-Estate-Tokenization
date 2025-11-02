;; Real Estate Tokenization - Property Token Manager Contract
;; Fractional property ownership with automated income distribution

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-property-exists (err u104))
(define-constant err-invalid-amount (err u105))

;; Data Variables
(define-data-var property-counter uint u0)
(define-data-var income-counter uint u0)

;; Data Maps

;; Properties registry
(define-map properties
  uint
  {
    property-address: (string-ascii 200),
    total-tokens: uint,
    tokens-issued: uint,
    current-valuation: uint,
    created-at: uint,
    is-active: bool,
    property-manager: principal
  }
)

;; Token ownership
(define-map token-balances
  { property-id: uint, owner: principal }
  uint
)

;; Income distributions
(define-map income-records
  uint
  {
    property-id: uint,
    amount: uint,
    distributed-at: uint,
    distribution-per-token: uint
  }
)

;; Dividend tracking
(define-map dividends
  { owner: principal, property-id: uint }
  {
    total-earned: uint,
    last-claimed: uint,
    pending: uint
  }
)

;; Property expenses
(define-map expenses
  { property-id: uint, expense-id: uint }
  {
    amount: uint,
    description: (string-ascii 100),
    recorded-at: uint,
    recorded-by: principal
  }
)

;; Property sale info
(define-map property-sales
  uint
  {
    is-for-sale: bool,
    sale-price: uint,
    initiated-at: uint
  }
)

;; Private Functions

(define-private (increment-property-counter)
  (let ((current (var-get property-counter)))
    (var-set property-counter (+ current u1))
    current
  )
)

(define-private (increment-income-counter)
  (let ((current (var-get income-counter)))
    (var-set income-counter (+ current u1))
    current
  )
)

(define-private (get-token-balance (property-id uint) (owner principal))
  (default-to u0 (map-get? token-balances { property-id: property-id, owner: owner }))
)

(define-private (calculate-ownership-percentage (property-id uint) (owner principal))
  (match (map-get? properties property-id)
    property
      (if (is-eq (get total-tokens property) u0)
        u0
        (/ (* (get-token-balance property-id owner) u10000) (get total-tokens property))
      )
    u0
  )
)

;; Public Functions

;; Tokenize a new property
(define-public (tokenize-property (property-address (string-ascii 200)) (total-tokens uint) (initial-valuation uint))
  (let ((property-id (increment-property-counter)))
    (if (not (is-eq tx-sender contract-owner))
      err-owner-only
      (if (<= total-tokens u0)
        err-invalid-amount
        (begin
          (map-set properties property-id {
            property-address: property-address,
            total-tokens: total-tokens,
            tokens-issued: u0,
            current-valuation: initial-valuation,
            created-at: stacks-block-height,
            is-active: true,
            property-manager: tx-sender
          })
          (ok property-id)
        )
      )
    )
  )
)

;; Issue tokens to investor
(define-public (issue-tokens (property-id uint) (recipient principal) (amount uint))
  (match (map-get? properties property-id)
    property (if (is-eq tx-sender (get property-manager property))
      (if (<= (+ (get tokens-issued property) amount) (get total-tokens property))
        (let (
          (current-balance (get-token-balance property-id recipient))
        )
          (begin
            (map-set token-balances
              { property-id: property-id, owner: recipient }
              (+ current-balance amount)
            )
            (map-set properties property-id
              (merge property {
                tokens-issued: (+ (get tokens-issued property) amount)
              })
            )
            (ok true)
          )
        )
        err-invalid-amount
      )
      err-unauthorized
    )
    err-not-found
  )
)

;; Distribute rental income
(define-public (distribute-income (property-id uint) (total-amount uint))
  (match (map-get? properties property-id)
    property (if (is-eq tx-sender (get property-manager property))
      (let (
        (income-id (increment-income-counter))
        (per-token (/ total-amount (get total-tokens property)))
      )
        (begin
          (map-set income-records income-id {
            property-id: property-id,
            amount: total-amount,
            distributed-at: stacks-block-height,
            distribution-per-token: per-token
          })
          (ok income-id)
        )
      )
      err-unauthorized
    )
    err-not-found
  )
)

;; Transfer property tokens
(define-public (transfer-shares (property-id uint) (recipient principal) (amount uint))
  (let (
    (sender-balance (get-token-balance property-id tx-sender))
    (recipient-balance (get-token-balance property-id recipient))
  )
    (if (>= sender-balance amount)
      (begin
        (map-set token-balances
          { property-id: property-id, owner: tx-sender }
          (- sender-balance amount)
        )
        (map-set token-balances
          { property-id: property-id, owner: recipient }
          (+ recipient-balance amount)
        )
        (ok true)
      )
      err-insufficient-balance
    )
  )
)

;; Update property valuation
(define-public (update-valuation (property-id uint) (new-valuation uint))
  (match (map-get? properties property-id)
    property (if (is-eq tx-sender (get property-manager property))
      (begin
        (map-set properties property-id
          (merge property { current-valuation: new-valuation })
        )
        (ok true)
      )
      err-unauthorized
    )
    err-not-found
  )
)

;; Record property expense
(define-public (record-expense (property-id uint) (expense-id uint) (amount uint) (description (string-ascii 100)))
  (match (map-get? properties property-id)
    property (if (is-eq tx-sender (get property-manager property))
      (begin
        (map-set expenses
          { property-id: property-id, expense-id: expense-id }
          {
            amount: amount,
            description: description,
            recorded-at: stacks-block-height,
            recorded-by: tx-sender
          }
        )
        (ok true)
      )
      err-unauthorized
    )
    err-not-found
  )
)

;; Initiate property sale
(define-public (initiate-sale (property-id uint) (sale-price uint))
  (match (map-get? properties property-id)
    property (if (is-eq tx-sender (get property-manager property))
      (begin
        (map-set property-sales property-id {
          is-for-sale: true,
          sale-price: sale-price,
          initiated-at: stacks-block-height
        })
        (ok true)
      )
      err-unauthorized
    )
    err-not-found
  )
)

;; Claim pending dividends
(define-public (claim-dividends (property-id uint))
  (let (
    (dividend-info (default-to { total-earned: u0, last-claimed: u0, pending: u0 }
      (map-get? dividends { owner: tx-sender, property-id: property-id })))
  )
    (if (> (get pending dividend-info) u0)
      (begin
        (map-set dividends
          { owner: tx-sender, property-id: property-id }
          (merge dividend-info {
            pending: u0,
            last-claimed: stacks-block-height
          })
        )
        (ok (get pending dividend-info))
      )
      (ok u0)
    )
  )
)

;; Deactivate property
(define-public (deactivate-property (property-id uint))
  (match (map-get? properties property-id)
    property (if (is-eq tx-sender contract-owner)
      (begin
        (map-set properties property-id
          (merge property { is-active: false })
        )
        (ok true)
      )
      err-owner-only
    )
    err-not-found
  )
)

;; Read-only Functions

(define-read-only (get-property-info (property-id uint))
  (ok (map-get? properties property-id))
)

(define-read-only (get-token-balance-public (property-id uint) (owner principal))
  (ok (get-token-balance property-id owner))
)

(define-read-only (get-pending-dividends (owner principal) (property-id uint))
  (ok (map-get? dividends { owner: owner, property-id: property-id }))
)

(define-read-only (get-property-value (property-id uint))
  (match (map-get? properties property-id)
    property (ok (some (get current-valuation property)))
    (ok none)
  )
)

(define-read-only (get-income-record (income-id uint))
  (ok (map-get? income-records income-id))
)

(define-read-only (get-ownership-percentage (property-id uint) (owner principal))
  (ok (calculate-ownership-percentage property-id owner))
)

(define-read-only (get-expense (property-id uint) (expense-id uint))
  (ok (map-get? expenses { property-id: property-id, expense-id: expense-id }))
)

(define-read-only (get-sale-info (property-id uint))
  (ok (map-get? property-sales property-id))
)

(define-read-only (get-property-counter)
  (ok (var-get property-counter))
)

(define-read-only (get-income-counter)
  (ok (var-get income-counter))
)

;; title: property-token-manager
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

