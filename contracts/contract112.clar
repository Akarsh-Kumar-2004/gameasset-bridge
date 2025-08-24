;; GameAsset Bridge - Cross-game asset transfer protocol
;; Clarity v3 compatible contract

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-TOKEN-OWNER (err u101))
(define-constant ERR-TOKEN-NOT-FOUND (err u102))
(define-constant ERR-INVALID-GAME (err u103))
(define-constant ERR-TRANSFER-FAILED (err u104))
(define-constant ERR-ALREADY-REGISTERED (err u105))
(define-constant ERR-INSUFFICIENT-BALANCE (err u106))
(define-constant ERR-INVALID-RECIPIENT (err u107))

;; Data Variables
(define-data-var next-token-id uint u1)
(define-data-var bridge-fee uint u1000000) ;; 1 STX in microSTX

;; Data Maps
;; Game registry - stores authorized games
(define-map games 
    { game-id: (string-ascii 50) }
    { 
        name: (string-utf8 100),
        owner: principal,
        active: bool,
        created-at: uint
    }
)

;; Asset registry - stores all bridgeable assets
(define-map assets
    { token-id: uint }
    {
        name: (string-utf8 100),
        description: (string-utf8 500),
        image-uri: (string-utf8 200),
        game-id: (string-ascii 50),
        rarity: (string-ascii 20),
        attributes: (string-utf8 1000),
        created-at: uint
    }
)

;; Asset ownership mapping
(define-map asset-owners
    { token-id: uint }
    { owner: principal }
)

;; Asset balances per user per game
(define-map balances
    { owner: principal, game-id: (string-ascii 50) }
    { count: uint }
)

;; Transfer history for auditing
(define-map transfer-history
    { transfer-id: uint }
    {
        token-id: uint,
        from-game: (string-ascii 50),
        to-game: (string-ascii 50),
        from-owner: principal,
        to-owner: principal,
        timestamp: uint,
        fee-paid: uint
    }
)

(define-data-var next-transfer-id uint u1)

;; Public Functions

;; Register a new game in the bridge
(define-public (register-game (game-id (string-ascii 50)) (name (string-utf8 100)))
    (let (
        (existing-game (map-get? games { game-id: game-id }))
    )
        (asserts! (is-none existing-game) ERR-ALREADY-REGISTERED)
        (ok (map-set games 
            { game-id: game-id }
            {
                name: name,
                owner: tx-sender,
                active: true,
                created-at: stacks-block-height
            }
        ))
    )
)

;; Mint a new asset (only game owners can mint for their game)
(define-public (mint-asset 
    (game-id (string-ascii 50))
    (name (string-utf8 100))
    (description (string-utf8 500))
    (image-uri (string-utf8 200))
    (rarity (string-ascii 20))
    (attributes (string-utf8 1000))
    (recipient principal)
)
    (let (
        (token-id (var-get next-token-id))
        (game-info (unwrap! (map-get? games { game-id: game-id }) ERR-INVALID-GAME))
    )
        (asserts! (is-eq tx-sender (get owner game-info)) ERR-OWNER-ONLY)
        (asserts! (get active game-info) ERR-INVALID-GAME)
        
        ;; Create the asset
        (map-set assets
            { token-id: token-id }
            {
                name: name,
                description: description,
                image-uri: image-uri,
                game-id: game-id,
                rarity: rarity,
                attributes: attributes,
                created-at: stacks-block-height
            }
        )
        
        ;; Set ownership
        (map-set asset-owners { token-id: token-id } { owner: recipient })
        
        ;; Update balance
        (update-balance recipient game-id 1)
        
        ;; Increment token ID
        (var-set next-token-id (+ token-id u1))
        
        (ok token-id)
    )
)

;; Transfer asset between games
(define-public (bridge-transfer 
    (token-id uint)
    (from-game (string-ascii 50))
    (to-game (string-ascii 50))
    (recipient principal)
)
    (let (
        (asset (unwrap! (map-get? assets { token-id: token-id }) ERR-TOKEN-NOT-FOUND))
        (current-owner (unwrap! (map-get? asset-owners { token-id: token-id }) ERR-TOKEN-NOT-FOUND))
        (from-game-info (unwrap! (map-get? games { game-id: from-game }) ERR-INVALID-GAME))
        (to-game-info (unwrap! (map-get? games { game-id: to-game }) ERR-INVALID-GAME))
        (transfer-id (var-get next-transfer-id))
        (fee (var-get bridge-fee))
    )
        ;; Verify ownership
        (asserts! (is-eq tx-sender (get owner current-owner)) ERR-NOT-TOKEN-OWNER)
        
        ;; Verify games are active
        (asserts! (get active from-game-info) ERR-INVALID-GAME)
        (asserts! (get active to-game-info) ERR-INVALID-GAME)
        
        ;; Pay bridge fee
        (try! (stx-transfer? fee tx-sender CONTRACT-OWNER))
        
        ;; Update asset game association
        (map-set assets 
            { token-id: token-id }
            (merge asset { game-id: to-game })
        )
        
        ;; Update ownership
        (map-set asset-owners { token-id: token-id } { owner: recipient })
        
        ;; Update balances
        (update-balance (get owner current-owner) from-game (- 0 1))
        (update-balance recipient to-game 1)
        
        ;; Record transfer history
        (map-set transfer-history
            { transfer-id: transfer-id }
            {
                token-id: token-id,
                from-game: from-game,
                to-game: to-game,
                from-owner: (get owner current-owner),
                to-owner: recipient,
                timestamp: stacks-block-height,
                fee-paid: fee
            }
        )
        
        (var-set next-transfer-id (+ transfer-id u1))
        (ok transfer-id)
    )
)

;; Admin function to update bridge fee
(define-public (set-bridge-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (var-set bridge-fee new-fee)
        (ok true)
    )
)

;; Admin function to deactivate a game
(define-public (deactivate-game (game-id (string-ascii 50)))
    (let (
        (game-info (unwrap! (map-get? games { game-id: game-id }) ERR-INVALID-GAME))
    )
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER) 
                     (is-eq tx-sender (get owner game-info))) ERR-OWNER-ONLY)
        (ok (map-set games 
            { game-id: game-id }
            (merge game-info { active: false })
        ))
    )
)

;; Read-only functions

;; Get asset details
(define-read-only (get-asset (token-id uint))
    (map-get? assets { token-id: token-id })
)

;; Get asset owner
(define-read-only (get-asset-owner (token-id uint))
    (map-get? asset-owners { token-id: token-id })
)

;; Get game details
(define-read-only (get-game (game-id (string-ascii 50)))
    (map-get? games { game-id: game-id })
)

;; Get user balance for a specific game
(define-read-only (get-balance (owner principal) (game-id (string-ascii 50)))
    (default-to { count: u0 } (map-get? balances { owner: owner, game-id: game-id }))
)

;; Get transfer history
(define-read-only (get-transfer (transfer-id uint))
    (map-get? transfer-history { transfer-id: transfer-id })
)

;; Get current bridge fee
(define-read-only (get-bridge-fee)
    (var-get bridge-fee)
)

;; Get next token ID
(define-read-only (get-next-token-id)
    (var-get next-token-id)
)

;; Private functions

;; Update balance helper function
(define-private (update-balance (owner principal) (game-id (string-ascii 50)) (change int))
    (let (
        (current-balance (get count (get-balance owner game-id)))
        (new-balance (if (>= change 0)
                        (+ current-balance (to-uint change))
                        (- current-balance (to-uint (- 0 change)))))
    )
        (map-set balances
            { owner: owner, game-id: game-id }
            { count: new-balance }
    )
)
)