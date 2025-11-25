;; RemitPrice - Cross-border Remittance Settlement Pricing
;; Advanced contract for managing remittance pricing and settlements

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-amount (err u101))
(define-constant err-invalid-rate (err u102))
(define-constant err-corridor-not-found (err u103))
(define-constant err-insufficient-balance (err u104))
(define-constant err-agent-not-found (err u105))
(define-constant err-agent-not-active (err u106))
(define-constant err-remittance-not-found (err u107))
(define-constant err-already-cancelled (err u108))
(define-constant err-cannot-cancel (err u109))
(define-constant err-limit-exceeded (err u110))
(define-constant err-kyc-required (err u111))

;; Data Variables
(define-data-var platform-fee-percentage uint u250) ;; 2.5% (basis points: 250/10000)
(define-data-var min-remittance-amount uint u1000000) ;; 1 STX minimum
(define-data-var max-remittance-amount uint u1000000000000) ;; 1M STX maximum
(define-data-var remittance-nonce uint u0)
(define-data-var total-volume uint u0)
(define-data-var total-fees-collected uint u0)

;; Data Maps
;; Exchange rates with bid/ask spread
(define-map exchange-rates 
  { from-country: (string-ascii 3), to-country: (string-ascii 3) }
  { 
    rate: uint,
    spread: uint, ;; in basis points
    last-updated: uint,
    is-active: bool
  }
)

;; Remittance tracking with enhanced features
(define-map remittances
  { remittance-id: uint }
  {
    sender: principal,
    recipient: principal,
    from-country: (string-ascii 3),
    to-country: (string-ascii 3),
    amount-sent: uint,
    amount-received: uint,
    fee-paid: uint,
    exchange-rate-used: uint,
    timestamp: uint,
    status: (string-ascii 20),
    agent: (optional principal),
    reference-number: (string-ascii 32)
  }
)

;; Agent/Partner management
(define-map agents
  { agent: principal }
  {
    name: (string-ascii 50),
    is-active: bool,
    commission-rate: uint, ;; basis points
    total-remittances: uint,
    total-volume: uint,
    countries-served: (list 10 (string-ascii 3)),
    joined-at: uint
  }
)

;; User profiles with limits and KYC
(define-map user-profiles
  { user: principal }
  {
    kyc-verified: bool,
    daily-limit: uint,
    daily-spent: uint,
    last-reset-day: uint,
    total-remittances: uint,
    total-volume: uint,
    registered-at: uint
  }
)

;; Currency corridor configuration
(define-map corridor-limits
  { from-country: (string-ascii 3), to-country: (string-ascii 3) }
  {
    min-amount: uint,
    max-amount: uint,
    daily-volume-cap: uint,
    current-daily-volume: uint,
    is-enabled: bool
  }
)

;; Fee tiers based on volume
(define-map fee-tiers
  { tier: uint }
  {
    min-volume: uint,
    fee-percentage: uint
  }
)

;; Promotional rates
(define-map promotions
  { promo-code: (string-ascii 20) }
  {
    discount-percentage: uint,
    valid-until: uint,
    max-uses: uint,
    current-uses: uint,
    is-active: bool
  }
)

;; Read-only functions
(define-read-only (get-exchange-rate (from (string-ascii 3)) (to (string-ascii 3)))
  (map-get? exchange-rates { from-country: from, to-country: to })
)

(define-read-only (get-platform-fee)
  (ok (var-get platform-fee-percentage))
)

(define-read-only (get-remittance (id uint))
  (map-get? remittances { remittance-id: id })
)

(define-read-only (get-agent-info (agent principal))
  (map-get? agents { agent: agent })
)

(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles { user: user })
)

(define-read-only (get-corridor-limits (from (string-ascii 3)) (to (string-ascii 3)))
  (map-get? corridor-limits { from-country: from, to-country: to })
)

(define-read-only (get-total-stats)
  (ok {
    total-volume: (var-get total-volume),
    total-fees: (var-get total-fees-collected),
    total-remittances: (var-get remittance-nonce)
  })
)

(define-read-only (calculate-user-fee (user principal) (amount uint))
  (let
    (
      (profile (get-user-profile user))
      (base-fee (var-get platform-fee-percentage))
    )
    (match profile
      user-data
        (let
          (
            (volume (get total-volume user-data))
            (discount (if (>= volume u100000000) u50 
                        (if (>= volume u50000000) u25 u0)))
          )
          (ok (- base-fee (/ (* base-fee discount) u100)))
        )
      (ok base-fee)
    )
  )
)

(define-read-only (calculate-remittance-cost 
  (amount uint) 
  (from (string-ascii 3)) 
  (to (string-ascii 3))
  (user principal)
  (promo (optional (string-ascii 20))))
  (let
    (
      (rate-data (unwrap! (get-exchange-rate from to) err-corridor-not-found))
      (exchange-rate (get rate rate-data))
      (spread (get spread rate-data))
      (user-fee (unwrap! (calculate-user-fee user amount) err-invalid-amount))
      (promo-discount (match promo
        promo-code (get-promo-discount promo-code)
        u0))
      (effective-fee (- user-fee (/ (* user-fee promo-discount) u100)))
      (fee (/ (* amount effective-fee) u10000))
      (spread-cost (/ (* amount spread) u10000))
      (total-cost (+ fee spread-cost))
      (amount-after-cost (- amount total-cost))
      (converted-amount (/ (* amount-after-cost exchange-rate) u1000000))
    )
    (ok {
      amount-sent: amount,
      base-fee: fee,
      spread-cost: spread-cost,
      total-cost: total-cost,
      amount-received: converted-amount,
      exchange-rate: exchange-rate,
      effective-fee-rate: effective-fee
    })
  )
)

(define-private (get-promo-discount (code (string-ascii 20)))
  (match (map-get? promotions { promo-code: code })
    promo-data
      (if (and (get is-active promo-data)
               (< stacks-block-height (get valid-until promo-data))
               (< (get current-uses promo-data) (get max-uses promo-data)))
        (get discount-percentage promo-data)
        u0)
    u0
  )
)

;; Admin functions
(define-public (set-exchange-rate 
  (from (string-ascii 3)) 
  (to (string-ascii 3)) 
  (rate uint)
  (spread uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> rate u0) err-invalid-rate)
    (ok (map-set exchange-rates
      { from-country: from, to-country: to }
      { 
        rate: rate,
        spread: spread,
        last-updated: stacks-block-height,
        is-active: true
      }
    ))
  )
)

(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-rate)
    (ok (var-set platform-fee-percentage new-fee))
  )
)

(define-public (set-remittance-limits (min uint) (max uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set min-remittance-amount min)
    (var-set max-remittance-amount max)
    (ok true)
  )
)

(define-public (register-agent 
  (agent principal)
  (name (string-ascii 50))
  (commission uint)
  (countries (list 10 (string-ascii 3))))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set agents
      { agent: agent }
      {
        name: name,
        is-active: true,
        commission-rate: commission,
        total-remittances: u0,
        total-volume: u0,
        countries-served: countries,
        joined-at: stacks-block-height
      }
    ))
  )
)

(define-public (toggle-agent-status (agent principal))
  (let
    (
      (agent-data (unwrap! (get-agent-info agent) err-agent-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set agents
      { agent: agent }
      (merge agent-data { is-active: (not (get is-active agent-data)) })
    ))
  )
)

(define-public (create-promotion
  (code (string-ascii 20))
  (discount uint)
  (valid-blocks uint)
  (max-uses uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set promotions
      { promo-code: code }
      {
        discount-percentage: discount,
        valid-until: (+ stacks-block-height valid-blocks),
        max-uses: max-uses,
        current-uses: u0,
        is-active: true
      }
    ))
  )
)

(define-public (set-corridor-limits
  (from (string-ascii 3))
  (to (string-ascii 3))
  (min uint)
  (max uint)
  (daily-cap uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set corridor-limits
      { from-country: from, to-country: to }
      {
        min-amount: min,
        max-amount: max,
        daily-volume-cap: daily-cap,
        current-daily-volume: u0,
        is-enabled: true
      }
    ))
  )
)

;; User functions
(define-public (register-user (daily-limit uint))
  (begin
    (ok (map-set user-profiles
      { user: tx-sender }
      {
        kyc-verified: false,
        daily-limit: daily-limit,
        daily-spent: u0,
        last-reset-day: stacks-block-height,
        total-remittances: u0,
        total-volume: u0,
        registered-at: stacks-block-height
      }
    ))
  )
)

(define-public (verify-kyc (user principal))
  (let
    (
      (profile (unwrap! (get-user-profile user) err-owner-only))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set user-profiles
      { user: user }
      (merge profile { kyc-verified: true })
    ))
  )
)

(define-public (create-remittance 
  (recipient principal)
  (from (string-ascii 3))
  (to (string-ascii 3))
  (amount uint)
  (reference (string-ascii 32))
  (promo (optional (string-ascii 20))))
  (let
    (
      (remittance-id (+ (var-get remittance-nonce) u1))
      (calculation (unwrap! (calculate-remittance-cost amount from to tx-sender promo) err-corridor-not-found))
      (user-profile (unwrap! (get-user-profile tx-sender) err-kyc-required))
      (rate-data (unwrap! (get-exchange-rate from to) err-corridor-not-found))
    )
    ;; Validations
    (asserts! (>= amount (var-get min-remittance-amount)) err-invalid-amount)
    (asserts! (<= amount (var-get max-remittance-amount)) err-invalid-amount)
    (asserts! (get is-active rate-data) err-corridor-not-found)
    (asserts! (<= (+ (get daily-spent user-profile) amount) (get daily-limit user-profile)) err-limit-exceeded)
    
    ;; Update user profile
    (map-set user-profiles
      { user: tx-sender }
      (merge user-profile {
        daily-spent: (+ (get daily-spent user-profile) amount),
        total-remittances: (+ (get total-remittances user-profile) u1),
        total-volume: (+ (get total-volume user-profile) amount)
      })
    )
    
    ;; Record remittance
    (map-set remittances
      { remittance-id: remittance-id }
      {
        sender: tx-sender,
        recipient: recipient,
        from-country: from,
        to-country: to,
        amount-sent: amount,
        amount-received: (get amount-received calculation),
        fee-paid: (get total-cost calculation),
        exchange-rate-used: (get exchange-rate calculation),
        timestamp: stacks-block-height,
        status: "completed",
        agent: none,
        reference-number: reference
      }
    )
    
    ;; Update totals
    (var-set remittance-nonce remittance-id)
    (var-set total-volume (+ (var-get total-volume) amount))
    (var-set total-fees-collected (+ (var-get total-fees-collected) (get total-cost calculation)))
    
    ;; Use promo if provided
    (match promo
      promo-code (use-promotion promo-code)
      true
    )
    
    (ok remittance-id)
  )
)

(define-private (use-promotion (code (string-ascii 20)))
  (match (map-get? promotions { promo-code: code })
    promo-data
      (begin
        (map-set promotions
          { promo-code: code }
          (merge promo-data { current-uses: (+ (get current-uses promo-data) u1) })
        )
        true
      )
    false
  )
)

(define-public (cancel-remittance (id uint))
  (let
    (
      (remittance (unwrap! (get-remittance id) err-remittance-not-found))
    )
    (asserts! (is-eq tx-sender (get sender remittance)) err-owner-only)
    (asserts! (is-eq (get status remittance) "completed") err-already-cancelled)
    (asserts! (< (- stacks-block-height (get timestamp remittance)) u144) err-cannot-cancel) ;; 24 hours
    
    (ok (map-set remittances
      { remittance-id: id }
      (merge remittance { status: "cancelled" })
    ))
  )
)

;; Initialize exchange rates
(map-set exchange-rates 
  { from-country: "USD", to-country: "EUR" }
  { rate: u850000, spread: u50, last-updated: u0, is-active: true }
)

(map-set exchange-rates 
  { from-country: "USD", to-country: "GBP" }
  { rate: u730000, spread: u50, last-updated: u0, is-active: true }
)

(map-set exchange-rates 
  { from-country: "USD", to-country: "NGN" }
  { rate: u1650000000, spread: u100, last-updated: u0, is-active: true }
)

(map-set exchange-rates 
  { from-country: "EUR", to-country: "USD" }
  { rate: u1176470, spread: u50, last-updated: u0, is-active: true }
)

(map-set exchange-rates 
  { from-country: "GBP", to-country: "USD" }
  { rate: u1369863, spread: u50, last-updated: u0, is-active: true }
)

;; Initialize fee tiers
(map-set fee-tiers { tier: u1 } { min-volume: u0, fee-percentage: u250 })
(map-set fee-tiers { tier: u2 } { min-volume: u50000000, fee-percentage: u200 })
(map-set fee-tiers { tier: u3 } { min-volume: u100000000, fee-percentage: u150 })