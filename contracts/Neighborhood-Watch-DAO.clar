(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-already-voted (err u104))
(define-constant err-voting-ended (err u105))

(define-constant badge-first-alert u1)
(define-constant badge-veteran-reporter u2)
(define-constant badge-generous-contributor u3)
(define-constant badge-active-voter u4)
(define-constant badge-proposal-creator u5)

(define-data-var base-proposal-fee uint u100000)
(define-data-var fee-adjustment-factor uint u50)
(define-data-var treasury-threshold-low uint u10000000)
(define-data-var treasury-threshold-high uint u50000000)
(define-data-var success-rate-threshold uint u60)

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


(define-map member-badges
  {member: principal, badge-id: uint}
  {earned-at: uint, criteria-met: uint}
)

(define-map badge-definitions
  uint
  {name: (string-ascii 50), description: (string-ascii 200), criteria: uint}
)

(define-data-var badge-initialized bool false)

(define-private (initialize-badges)
  (begin
    (map-set badge-definitions badge-first-alert 
      {name: "First Responder", description: "Submitted your first security alert", criteria: u1})
    (map-set badge-definitions badge-veteran-reporter 
      {name: "Vigilant Guardian", description: "Submitted 10 security alerts", criteria: u10})
    (map-set badge-definitions badge-generous-contributor 
      {name: "Community Pillar", description: "Contributed 5M microSTX", criteria: u5000000})
    (map-set badge-definitions badge-active-voter 
      {name: "Democratic Voice", description: "Voted on 5 proposals", criteria: u5})
    (map-set badge-definitions badge-proposal-creator 
      {name: "Solution Architect", description: "Created your first proposal", criteria: u1})
    (var-set badge-initialized true)))

(define-private (check-and-award-badge (member principal) (badge-id uint) (current-count uint))
  (let ((badge-def (unwrap! (map-get? badge-definitions badge-id) false))
        (badge-key {member: member, badge-id: badge-id}))
    (if (and (>= current-count (get criteria badge-def))
             (is-none (map-get? member-badges badge-key)))
      (begin
        (map-set member-badges badge-key 
          {earned-at: stacks-block-height, criteria-met: current-count})
        true)
      false)))

(define-private (count-member-alerts (member principal))
  (let ((total-alerts (var-get alert-counter)))
    (fold check-alert-reporter (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10) u0)))

(define-private (check-alert-reporter (alert-id uint) (count uint))
  (match (map-get? security-alerts alert-id)
    alert-data (if (is-eq (get reporter alert-data) tx-sender) (+ count u1) count)
    count))

(define-private (count-member-votes (member principal))
  (let ((total-proposals (var-get proposal-counter)))
    (fold check-vote-participation (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10) u0)))

(define-private (check-vote-participation (proposal-id uint) (count uint))
  (if (is-some (map-get? member-votes {proposal-id: proposal-id, voter: tx-sender}))
    (+ count u1) 
    count))

(define-private (count-member-proposals (member principal))
  (let ((total-proposals (var-get proposal-counter)))
    (fold check-proposal-creator (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10) u0)))

(define-private (check-proposal-creator (proposal-id uint) (count uint))
  (match (map-get? proposals proposal-id)
    proposal-data (if (is-eq (get creator proposal-data) tx-sender) (+ count u1) count)
    count))

(define-public (trigger-badge-check (member principal))
  (let ((member-data (unwrap! (map-get? dao-members member) err-unauthorized)))
    (if (not (var-get badge-initialized)) (initialize-badges) true)
    (check-and-award-badge member badge-first-alert (count-member-alerts member))
    (check-and-award-badge member badge-veteran-reporter (count-member-alerts member))
    (check-and-award-badge member badge-generous-contributor (get contribution member-data))
    (check-and-award-badge member badge-active-voter (count-member-votes member))
    (check-and-award-badge member badge-proposal-creator (count-member-proposals member))
    (ok true)))

(define-read-only (get-member-badges (member principal))
  (let ((badges (list 
    (map-get? member-badges {member: member, badge-id: badge-first-alert})
    (map-get? member-badges {member: member, badge-id: badge-veteran-reporter})
    (map-get? member-badges {member: member, badge-id: badge-generous-contributor})
    (map-get? member-badges {member: member, badge-id: badge-active-voter})
    (map-get? member-badges {member: member, badge-id: badge-proposal-creator}))))
    badges))

(define-read-only (get-badge-definition (badge-id uint))
  (map-get? badge-definitions badge-id))


(define-map proposal-outcomes
  uint
  {successful: bool, total-votes: uint}
)

(define-private (calculate-dynamic-fee)
  (let ((treasury-balance (stx-get-balance (as-contract tx-sender)))
        (base-fee (var-get base-proposal-fee))
        (adjustment (var-get fee-adjustment-factor))
        (success-rate (calculate-success-rate))
        (treasury-factor (calculate-treasury-factor treasury-balance))
        (success-factor (calculate-success-factor success-rate)))
    (+ base-fee (* adjustment (+ treasury-factor success-factor)))))

(define-private (calculate-treasury-factor (balance uint))
  (if (< balance (var-get treasury-threshold-low))
    u3
    (if (> balance (var-get treasury-threshold-high))
      u0
      u1)))

(define-private (calculate-success-factor (rate uint))
  (if (< rate (var-get success-rate-threshold))
    u2
    u0))

(define-private (calculate-success-rate)
  (let ((total-proposals (var-get proposal-counter)))
    (if (is-eq total-proposals u0)
      u100
      (/ (* (count-successful-proposals) u100) total-proposals))))

(define-private (count-successful-proposals)
  (fold count-successful (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10) u0))

(define-private (count-successful (proposal-id uint) (count uint))
  (match (map-get? proposal-outcomes proposal-id)
    outcome (if (get successful outcome) (+ count u1) count)
    count))

(define-public (create-proposal-with-fee (title (string-ascii 100))
                                        (description (string-ascii 500))
                                        (amount uint)
                                        (alert-id uint))
  (let ((proposal-id (+ (var-get proposal-counter) u1))
        (voting-period u144)
        (dynamic-fee (calculate-dynamic-fee)))
    (asserts! (is-some (map-get? dao-members tx-sender)) err-unauthorized)
    (asserts! (>= amount (var-get min-proposal-amount)) err-insufficient-funds)
    (asserts! (is-some (map-get? security-alerts alert-id)) err-not-found)
    (try! (stx-transfer? dynamic-fee tx-sender (as-contract tx-sender)))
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

(define-public (finalize-proposal-outcome (proposal-id uint))
  (let ((proposal (unwrap! (map-get? proposals proposal-id) err-not-found)))
    (asserts! (>= stacks-block-height (get voting-ends proposal)) err-voting-ended)
    (asserts! (not (is-some (map-get? proposal-outcomes proposal-id))) err-already-voted)
    (map-set proposal-outcomes proposal-id {
      successful: (> (get votes-for proposal) (get votes-against proposal)),
      total-votes: (+ (get votes-for proposal) (get votes-against proposal))
    })
    (ok true)))

(define-read-only (get-current-proposal-fee)
  (calculate-dynamic-fee))

(define-read-only (get-proposal-success-rate)
  (calculate-success-rate))


(define-map vote-delegations
  principal
  {delegate-to: principal, delegated-at: uint, active: bool}
)

(define-map delegation-count
  principal
  uint
)

(define-public (delegate-voting-power (delegate-to principal))
  (let ((member (unwrap! (map-get? dao-members tx-sender) err-unauthorized))
        (delegate-member (unwrap! (map-get? dao-members delegate-to) err-not-found)))
    (asserts! (not (is-eq tx-sender delegate-to)) err-unauthorized)
    (asserts! (is-none (get-active-delegate delegate-to)) err-unauthorized)
    (map-set vote-delegations tx-sender {
      delegate-to: delegate-to,
      delegated-at: stacks-block-height,
      active: true
    })
    (map-set delegation-count delegate-to 
      (+ (default-to u0 (map-get? delegation-count delegate-to)) u1))
    (ok true)))

(define-public (revoke-delegation)
  (let ((delegation (unwrap! (map-get? vote-delegations tx-sender) err-not-found)))
    (asserts! (get active delegation) err-unauthorized)
    (map-set vote-delegations tx-sender (merge delegation {active: false}))
    (map-set delegation-count (get delegate-to delegation)
      (- (default-to u0 (map-get? delegation-count (get delegate-to delegation))) u1))
    (ok true)))

(define-public (vote-with-delegation (proposal-id uint) (vote-for bool))
  (let ((proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
        (member (unwrap! (map-get? dao-members tx-sender) err-unauthorized))
        (vote-key {proposal-id: proposal-id, voter: tx-sender})
        (voting-power (get-voting-power tx-sender)))
    (asserts! (is-none (map-get? member-votes vote-key)) err-already-voted)
    (asserts! (< stacks-block-height (get voting-ends proposal)) err-voting-ended)
    (asserts! (is-none (get-active-delegate tx-sender)) err-unauthorized)
    (map-set member-votes vote-key true)
    (if vote-for
      (map-set proposals proposal-id
        (merge proposal {votes-for: (+ (get votes-for proposal) voting-power)}))
      (map-set proposals proposal-id
        (merge proposal {votes-against: (+ (get votes-against proposal) voting-power)})))
    (ok voting-power)))

(define-read-only (get-voting-power (member principal))
  (+ u1 (default-to u0 (map-get? delegation-count member))))

(define-read-only (get-active-delegate (member principal))
  (match (map-get? vote-delegations member)
    delegation (if (get active delegation) (some (get delegate-to delegation)) none)
    none))

(define-read-only (get-delegation-info (member principal))
  (map-get? vote-delegations member))

(define-read-only (get-delegator-count (delegate principal))
  (default-to u0 (map-get? delegation-count delegate)))

(define-read-only (is-delegating (member principal))
  (match (map-get? vote-delegations member)
    delegation (get active delegation)
    false))


(define-data-var alert-bounty-bps uint u500)

(define-read-only (get-proposal-bounty (proposal-id uint))
  (match (map-get? proposals proposal-id)
    p (let ((bps (var-get alert-bounty-bps))
            (amt (get amount p)))
         (some (/ (* amt bps) u10000)))
    none))

(define-public (set-alert-bounty-bps (new-bps uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-bps u10000) err-unauthorized)
    (var-set alert-bounty-bps new-bps)
    (ok true)))

(define-public (execute-proposal-with-bounty (proposal-id uint))
  (let ((proposal (unwrap! (map-get? proposals proposal-id) err-not-found)))
    (asserts! (>= stacks-block-height (get voting-ends proposal)) err-voting-ended)
    (asserts! (not (get executed proposal)) err-unauthorized)
    (asserts! (> (get votes-for proposal) (get votes-against proposal)) err-unauthorized)
    (let ((alert (unwrap! (map-get? security-alerts (get alert-id proposal)) err-not-found))
          (amt (get amount proposal))
          (bps (var-get alert-bounty-bps)))
      (let ((bounty (/ (* amt bps) u10000))
            (treasury (stx-get-balance (as-contract tx-sender))))
        (asserts! (>= treasury (+ amt bounty)) err-insufficient-funds)
        (map-set proposals proposal-id (merge proposal {executed: true}))
        (try! (stx-transfer? amt (as-contract tx-sender) (get creator proposal)))
        (and (> bounty u0)
             (is-ok (stx-transfer? bounty (as-contract tx-sender) (get reporter alert))))
        (ok true)))))
        