;; PropertyRegistry
;; Smart contract for managing real-world asset ownership records
;; Implements secure ownership tracking, transfer validation, and history logging

;; Constants
(define-constant ERR-NOT-AUTHORIZED (err u1))
(define-constant ERR-INVALID-ASSET (err u2))
(define-constant ERR-ASSET-EXISTS (err u3))
(define-constant ERR-NOT-OWNER (err u4))
(define-constant ERR-INVALID-ACTION (err u5))
(define-constant ERR-INVALID-PARAM (err u6))
(define-constant CONTRACT-OWNER tx-sender)
(define-constant STATUS-ACTIVE "active")

;; Data Maps
(define-map assets
    { asset-id: (string-utf8 36) }
    {
        owner: principal,
        metadata: (string-utf8 256),
        registered-at: uint,
        status: (string-ascii 6)
    }
)

(define-map ownership-history
    { asset-id: (string-utf8 36), entry-index: uint }
    {
        previous-owner: principal,
        new-owner: principal,
        timestamp: uint,
        transaction-hash: (buff 32)
    }
)

(define-map asset-indices
    { asset-id: (string-utf8 36) }
    { current-index: uint }
)

;; Private Functions
(define-private (validate-asset-id (asset-id (string-utf8 36)))
    (if (> (len asset-id) u0)
        (ok asset-id)
        ERR-INVALID-PARAM
    )
)

(define-private (validate-metadata (metadata (string-utf8 256)))
    (if (> (len metadata) u0)
        (ok metadata)
        ERR-INVALID-PARAM
    )
)

(define-private (verify-asset-exists (asset-id (string-utf8 36)))
    (let
        (
            (validated-id (try! (validate-asset-id asset-id)))
            (asset-exists (is-some (map-get? assets { asset-id: validated-id })))
        )
        (if asset-exists
            (ok true)
            ERR-INVALID-ASSET
        )
    )
)

(define-private (confirm-ownership-rights (asset-id (string-utf8 36)) (caller principal))
    (let
        (
            (validated-id (try! (validate-asset-id asset-id)))
            (asset-data (unwrap! (map-get? assets { asset-id: validated-id }) ERR-INVALID-ASSET))
        )
        (if (is-eq (get owner asset-data) caller)
            (ok true)
            ERR-NOT-OWNER
        )
    )
)

(define-private (record-transfer
    (asset-id (string-utf8 36))
    (previous-owner principal)
    (new-owner principal)
    (transaction-hash (buff 32)))
    (let
        (
            (validated-id (try! (validate-asset-id asset-id)))
            (index-data (default-to { current-index: u0 }
                (map-get? asset-indices { asset-id: validated-id })))
            (updated-index (+ (get current-index index-data) u1))
        )
        (begin
            (map-set ownership-history
                { asset-id: validated-id, entry-index: updated-index }
                {
                    previous-owner: previous-owner,
                    new-owner: new-owner,
                    timestamp: block-height,
                    transaction-hash: transaction-hash
                }
            )
            (map-set asset-indices
                { asset-id: validated-id }
                { current-index: updated-index }
            )
            (ok updated-index)
        )
    )
)

;; Public Functions
(define-public (register-asset 
    (asset-id (string-utf8 36))
    (metadata (string-utf8 256)))
    (let
        (
            (caller tx-sender)
            (validated-id (try! (validate-asset-id asset-id)))
            (validated-metadata (try! (validate-metadata metadata)))
            (asset-exists (is-some (map-get? assets { asset-id: validated-id })))
        )
        (if asset-exists
            ERR-ASSET-EXISTS
            (begin
                (map-set assets
                    { asset-id: validated-id }
                    {
                        owner: caller,
                        metadata: validated-metadata,
                        registered-at: block-height,
                        status: STATUS-ACTIVE
                    }
                )
                (record-transfer validated-id CONTRACT-OWNER caller (hash160 1))
            )
        )
    )
)

(define-public (transfer-ownership
    (asset-id (string-utf8 36))
    (new-owner principal))
    (let
        (
            (caller tx-sender)
            (validated-id (try! (validate-asset-id asset-id)))
            (ownership-verified (try! (confirm-ownership-rights validated-id caller)))
            (asset-data (unwrap! (map-get? assets { asset-id: validated-id }) ERR-INVALID-ASSET))
        )
        (begin
            (map-set assets
                { asset-id: validated-id }
                (merge asset-data { owner: new-owner })
            )
            (record-transfer 
                validated-id 
                caller 
                new-owner 
                (hash160 block-height)
            )
        )
    )
)

;; Read-only Functions
(define-read-only (get-asset-owner (asset-id (string-utf8 36)))
    (let
        (
            (validated-id (try! (validate-asset-id asset-id)))
            (asset-data (map-get? assets { asset-id: validated-id }))
        )
        (ok (get owner (unwrap! asset-data ERR-INVALID-ASSET)))
    )
)

(define-read-only (get-transfer-history (asset-id (string-utf8 36)))
    (let
        (
            (validated-id (try! (validate-asset-id asset-id)))
            (asset-verified (try! (verify-asset-exists validated-id)))
            (index-data (unwrap! 
                (map-get? asset-indices { asset-id: validated-id })
                ERR-INVALID-ASSET))
            (current-index (get current-index index-data))
        )
        (ok {
            asset-id: validated-id,
            total-transfers: current-index,
            latest-transfer: (map-get? ownership-history 
                { asset-id: validated-id, entry-index: current-index })
        })
    )
)

(define-read-only (get-asset-status (asset-id (string-utf8 36)))
    (let
        (
            (validated-id (try! (validate-asset-id asset-id)))
            (asset-data (map-get? assets { asset-id: validated-id }))
        )
        (if (is-some asset-data)
            (ok (get status (unwrap! asset-data ERR-INVALID-ASSET)))
            ERR-INVALID-ASSET
        )
    )
)