;; Faith-Based Donation Tracker Smart Contract
;; A comprehensive system for managing donations, campaigns, and fund tracking for religious organizations

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-campaign-not-found (err u103))
(define-constant err-campaign-ended (err u104))
(define-constant err-campaign-exists (err u105))
(define-constant err-invalid-parameters (err u106))
(define-constant err-insufficient-funds (err u107))
(define-constant err-expenditure-not-found (err u108))
(define-constant err-already-administrator (err u109))
(define-constant err-not-administrator (err u110))
(define-constant err-cannot-remove-owner (err u111))
(define-constant err-campaign-active (err u112))

;; Data Variables
(define-data-var total-donations-received uint u0)
(define-data-var total-expenditures uint u0)
(define-data-var campaign-counter uint u0)
(define-data-var expenditure-counter uint u0)
(define-data-var donation-counter uint u0)

;; Data Maps

;; Administrator management
(define-map administrators principal bool)

;; Campaign structure: stores all fundraising campaigns
(define-map campaigns
  uint
  {
    name: (string-ascii 100),
    description: (string-ascii 500),
    goal-amount: uint,
    raised-amount: uint,
    start-block: uint,
    end-block: uint,
    creator: principal,
    is-active: bool,
    category: (string-ascii 50)
  }
)

;; Donation records: tracks individual donations
(define-map donations
  uint
  {
    donor: principal,
    amount: uint,
    campaign-id: (optional uint),
    block-height: uint,
    is-anonymous: bool,
    message: (string-ascii 200)
  }
)

;; Donor total contributions
(define-map donor-totals principal uint)

;; Campaign-specific donor contributions
(define-map campaign-donor-contributions
  { campaign-id: uint, donor: principal }
  uint
)

;; Expenditure records: tracks how funds are spent
(define-map expenditures
  uint
  {
    amount: uint,
    category: (string-ascii 50),
    description: (string-ascii 300),
    recipient: (optional principal),
    block-height: uint,
    approved-by: principal,
    campaign-id: (optional uint)
  }
)

;; Campaign expenditure totals
(define-map campaign-expenditures uint uint)

;; Donor donation count
(define-map donor-donation-count principal uint)

;; Initialize contract owner as administrator
(map-set administrators contract-owner true)

;; Private Functions

(define-private (is-administrator (account principal))
  (default-to false (map-get? administrators account))
)

(define-private (get-campaign-balance (campaign-id uint))
  (match (map-get? campaigns campaign-id)
    campaign
      (let
        (
          (raised (get raised-amount campaign))
          (spent (default-to u0 (map-get? campaign-expenditures campaign-id)))
        )
        (- raised spent)
      )
    u0
  )
)


;; Read-Only Functions

(define-read-only (get-total-donations)
  (var-get total-donations-received)
)

(define-read-only (get-total-expenditures)
  (var-get total-expenditures)
)

(define-read-only (get-current-balance)
  (- (var-get total-donations-received) (var-get total-expenditures))
)

(define-read-only (get-campaign-info (campaign-id uint))
  (map-get? campaigns campaign-id)
)

(define-read-only (get-campaign-current-balance (campaign-id uint))
  (ok (get-campaign-balance campaign-id))
)

(define-read-only (get-donation-info (donation-id uint))
  (map-get? donations donation-id)
)

(define-read-only (get-expenditure-info (expenditure-id uint))
  (map-get? expenditures expenditure-id)
)

(define-read-only (get-donor-total (donor principal))
  (default-to u0 (map-get? donor-totals donor))
)

(define-read-only (get-donor-campaign-contribution (campaign-id uint) (donor principal))
  (default-to u0 (map-get? campaign-donor-contributions { campaign-id: campaign-id, donor: donor }))
)

(define-read-only (get-campaign-total-expenditures (campaign-id uint))
  (default-to u0 (map-get? campaign-expenditures campaign-id))
)

(define-read-only (check-administrator (account principal))
  (ok (is-administrator account))
)

(define-read-only (get-donation-count)
  (ok (var-get donation-counter))
)

(define-read-only (get-campaign-count)
  (ok (var-get campaign-counter))
)

(define-read-only (get-expenditure-count)
  (ok (var-get expenditure-counter))
)

(define-read-only (get-donor-donation-count (donor principal))
  (ok (default-to u0 (map-get? donor-donation-count donor)))
)

(define-read-only (calculate-campaign-progress (campaign-id uint))
  (match (map-get? campaigns campaign-id)
    campaign
      (let
        (
          (goal (get goal-amount campaign))
          (raised (get raised-amount campaign))
        )
        (if (> goal u0)
          (ok (/ (* raised u100) goal))
          (ok u0)
        )
      )
    err-campaign-not-found
  )
)

;; Public Functions - Campaign Management

(define-public (create-campaign
  (name (string-ascii 100))
  (description (string-ascii 500))
  (goal-amount uint)
  (duration-blocks uint)
  (category (string-ascii 50))
)
  (let
    (
      (campaign-id (var-get campaign-counter))
    )
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (> goal-amount u0) err-invalid-amount)
    (asserts! (> duration-blocks u0) err-invalid-parameters)
    
    (map-set campaigns campaign-id
      {
        name: name,
        description: description,
        goal-amount: goal-amount,
        raised-amount: u0,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height duration-blocks),
        creator: tx-sender,
        is-active: true,
        category: category
      }
    )
    (var-set campaign-counter (+ campaign-id u1))
    (ok campaign-id)
  )
)

(define-public (update-campaign-status (campaign-id uint) (active bool))
  (let
    (
      (campaign (unwrap! (map-get? campaigns campaign-id) err-campaign-not-found))
    )
    (asserts! (is-administrator tx-sender) err-not-authorized)
    
    (map-set campaigns campaign-id
      (merge campaign { is-active: active })
    )
    (ok true)
  )
)

(define-public (extend-campaign-deadline (campaign-id uint) (additional-blocks uint))
  (let
    (
      (campaign (unwrap! (map-get? campaigns campaign-id) err-campaign-not-found))
      (current-end (get end-block campaign))
    )
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (get is-active campaign) err-campaign-ended)
    (asserts! (> additional-blocks u0) err-invalid-parameters)
    
    (map-set campaigns campaign-id
      (merge campaign { end-block: (+ current-end additional-blocks) })
    )
    (ok true)
  )
)

;; Public Functions - Donation Management

(define-public (donate-general (amount uint) (message (string-ascii 200)))
  (let
    (
      (donation-id (var-get donation-counter))
      (donor-current-total (get-donor-total tx-sender))
      (donor-count (default-to u0 (map-get? donor-donation-count tx-sender)))
    )
    (asserts! (> amount u0) err-invalid-amount)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set donations donation-id
      {
        donor: tx-sender,
        amount: amount,
        campaign-id: none,
        block-height: stacks-block-height,
        is-anonymous: false,
        message: message
      }
    )
    
    (map-set donor-totals tx-sender (+ donor-current-total amount))
    (map-set donor-donation-count tx-sender (+ donor-count u1))
    (var-set total-donations-received (+ (var-get total-donations-received) amount))
    (var-set donation-counter (+ donation-id u1))
    
    (ok donation-id)
  )
)

(define-public (donate-to-campaign
  (campaign-id uint)
  (amount uint)
  (message (string-ascii 200))
  (anonymous bool)
)
  (let
    (
      (campaign (unwrap! (map-get? campaigns campaign-id) err-campaign-not-found))
      (donation-id (var-get donation-counter))
      (donor-current-total (get-donor-total tx-sender))
      (campaign-donor-total (get-donor-campaign-contribution campaign-id tx-sender))
      (donor-count (default-to u0 (map-get? donor-donation-count tx-sender)))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (get is-active campaign) err-campaign-ended)
    (asserts! (<= stacks-block-height (get end-block campaign)) err-campaign-ended)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set donations donation-id
      {
        donor: tx-sender,
        amount: amount,
        campaign-id: (some campaign-id),
        block-height: stacks-block-height,
        is-anonymous: anonymous,
        message: message
      }
    )
    
    (map-set campaigns campaign-id
      (merge campaign { raised-amount: (+ (get raised-amount campaign) amount) })
    )
    
    (map-set donor-totals tx-sender (+ donor-current-total amount))
    (map-set campaign-donor-contributions
      { campaign-id: campaign-id, donor: tx-sender }
      (+ campaign-donor-total amount)
    )
    (map-set donor-donation-count tx-sender (+ donor-count u1))
    (var-set total-donations-received (+ (var-get total-donations-received) amount))
    (var-set donation-counter (+ donation-id u1))
    
    (ok donation-id)
  )
)

;; Public Functions - Expenditure Management

(define-public (record-expenditure
  (amount uint)
  (category (string-ascii 50))
  (description (string-ascii 300))
  (recipient (optional principal))
  (campaign-id (optional uint))
)
  (let
    (
      (expenditure-id (var-get expenditure-counter))
      (current-balance (get-current-balance))
    )
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount current-balance) err-insufficient-funds)
    
    ;; If campaign-id is provided, verify campaign exists and has sufficient balance
    (match campaign-id
      cid
        (let
          (
            (campaign (unwrap! (map-get? campaigns cid) err-campaign-not-found))
            (campaign-balance (get-campaign-balance cid))
            (campaign-spent (default-to u0 (map-get? campaign-expenditures cid)))
          )
          (asserts! (<= amount campaign-balance) err-insufficient-funds)
          (map-set campaign-expenditures cid (+ campaign-spent amount))
          true
        )
      true
    )
    
    (map-set expenditures expenditure-id
      {
        amount: amount,
        category: category,
        description: description,
        recipient: recipient,
        block-height: stacks-block-height,
        approved-by: tx-sender,
        campaign-id: campaign-id
      }
    )
    
    (var-set total-expenditures (+ (var-get total-expenditures) amount))
    (var-set expenditure-counter (+ expenditure-id u1))
    
    (ok expenditure-id)
  )
)

(define-public (disburse-funds (amount uint) (recipient principal))
  (begin
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount (get-current-balance)) err-insufficient-funds)
    
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (ok true)
  )
)

;; Public Functions - Administrator Management

(define-public (add-administrator (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (is-administrator new-admin)) err-already-administrator)
    
    (map-set administrators new-admin true)
    (ok true)
  )
)

(define-public (remove-administrator (admin principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (is-eq admin contract-owner)) err-cannot-remove-owner)
    (asserts! (is-administrator admin) err-not-administrator)
    
    (map-set administrators admin false)
    (ok true)
  )
)

;; Public Functions - Reporting and Analytics

(define-public (get-financial-summary)
  (ok
    {
      total-donations: (var-get total-donations-received),
      total-expenditures: (var-get total-expenditures),
      current-balance: (get-current-balance),
      total-campaigns: (var-get campaign-counter),
      total-donation-count: (var-get donation-counter)
    }
  )
)

(define-public (get-campaign-summary (campaign-id uint))
  (let
    (
      (campaign (unwrap! (map-get? campaigns campaign-id) err-campaign-not-found))
      (total-spent (default-to u0 (map-get? campaign-expenditures campaign-id)))
      (remaining-balance (get-campaign-balance campaign-id))
    )
    (ok
      {
        campaign-info: campaign,
        total-expenditures: total-spent,
        remaining-balance: remaining-balance,
        progress-percentage: (unwrap-panic (calculate-campaign-progress campaign-id))
      }
    )
  )
)

;; title: donation-tracker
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

