(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-already-voted (err u104))
(define-constant err-voting-ended (err u105))

(define-data-var proposal-counter uint u0)
(define-data-var alert-counter uint u0)
(define-data-var min-proposal-amount uint u1000000)

(define-map security-alerts
  uint
  {
    reporter: principal,
    location: (string-ascii 100),
    description: (string-ascii 500),
    severity: uint,
    timestamp: uint,
    status: (string-ascii 20)
  }
)

(define-map proposals
  uint
  {
    creator: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    amount: uint,
    votes-for: uint,
    votes-against: uint,
    created-at: uint,
    voting-ends: uint,
    executed: bool,
    alert-id: uint
  }
)

(define-map member-votes
  {proposal-id: uint, voter: principal}
  bool
)

(define-map dao-members
  principal
  {
    joined-at: uint,
    contribution: uint,
    reputation: uint
  }
)

(define-public (join-dao)
  (let ((current-member (map-get? dao-members tx-sender)))
    (if (is-none current-member)
      (begin
        (map-set dao-members tx-sender {
          joined-at: stacks-block-height,
          contribution: u0,
          reputation: u10
        })
        (ok true))
      (ok false))))

(define-public (submit-alert (location (string-ascii 100)) 
                            (description (string-ascii 500)) 
                            (severity uint))
  (let ((alert-id (+ (var-get alert-counter) u1)))
    (asserts! (is-some (map-get? dao-members tx-sender)) err-unauthorized)
    (map-set security-alerts alert-id {
      reporter: tx-sender,
      location: location,
      description: description,
      severity: severity,
      timestamp: stacks-block-height,
      status: "active"
    })
    (var-set alert-counter alert-id)
    (ok alert-id)))

(define-public (create-proposal (title (string-ascii 100))
                               (description (string-ascii 500))
                               (amount uint)
                               (alert-id uint))
  (let ((proposal-id (+ (var-get proposal-counter) u1))
        (voting-period u144))
    (asserts! (is-some (map-get? dao-members tx-sender)) err-unauthorized)
    (asserts! (>= amount (var-get min-proposal-amount)) err-insufficient-funds)
    (asserts! (is-some (map-get? security-alerts alert-id)) err-not-found)
    (map-set proposals proposal-id {
      creator: tx-sender,
      title: title,
      description: description,
      amount: amount,
      votes-for: u0,
      votes-against: u0,
      created-at: stacks-block-height,
      voting-ends: (+ stacks-block-height voting-period),
      executed: false,
      alert-id: alert-id
    })
    (var-set proposal-counter proposal-id)
    (ok proposal-id)))

(define-public (vote-proposal (proposal-id uint) (vote-for bool))
  (let ((proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
        (member (unwrap! (map-get? dao-members tx-sender) err-unauthorized))
        (vote-key {proposal-id: proposal-id, voter: tx-sender}))
    (asserts! (is-none (map-get? member-votes vote-key)) err-already-voted)
    (asserts! (< stacks-block-height (get voting-ends proposal)) err-voting-ended)
    (map-set member-votes vote-key true)
    (if vote-for
      (map-set proposals proposal-id
        (merge proposal {votes-for: (+ (get votes-for proposal) u1)}))
      (map-set proposals proposal-id
        (merge proposal {votes-against: (+ (get votes-against proposal) u1)})))
    (ok true)))

(define-public (execute-proposal (proposal-id uint))
  (let ((proposal (unwrap! (map-get? proposals proposal-id) err-not-found)))
    (asserts! (>= stacks-block-height (get voting-ends proposal)) err-voting-ended)
    (asserts! (not (get executed proposal)) err-unauthorized)
    (asserts! (> (get votes-for proposal) (get votes-against proposal)) err-unauthorized)
    (map-set proposals proposal-id (merge proposal {executed: true}))
    (try! (stx-transfer? (get amount proposal) (as-contract tx-sender) (get creator proposal)))
    (ok true)))

(define-public (contribute-funds (amount uint))
  (let ((member (unwrap! (map-get? dao-members tx-sender) err-unauthorized)))
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set dao-members tx-sender
      (merge member {
        contribution: (+ (get contribution member) amount),
        reputation: (+ (get reputation member) (/ amount u100000))
      }))
    (ok true)))

(define-public (update-alert-status (alert-id uint) (status (string-ascii 20)))
  (let ((alert (unwrap! (map-get? security-alerts alert-id) err-not-found)))
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (is-eq tx-sender (get reporter alert))) err-unauthorized)
    (map-set security-alerts alert-id (merge alert {status: status}))
    (ok true)))

(define-read-only (get-alert (alert-id uint))
  (map-get? security-alerts alert-id))

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id))

(define-read-only (get-member (member principal))
  (map-get? dao-members member))

(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender)))

(define-read-only (get-alert-count)
  (var-get alert-counter))

(define-read-only (get-proposal-count)
  (var-get proposal-counter))

(define-read-only (has-voted (proposal-id uint) (voter principal))
  (is-some (map-get? member-votes {proposal-id: proposal-id, voter: voter})))
