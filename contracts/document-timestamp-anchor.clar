;; Document Timestamp Anchor Contract
;; Records document hashes with precise timestamps, manages ownership claims,
;; enables third-party verification, and provides legal admissibility evidence

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-unauthorized (err u100))
(define-constant err-document-exists (err u101))
(define-constant err-document-not-found (err u102))
(define-constant err-invalid-hash (err u103))
(define-constant err-already-claimed (err u104))
(define-constant err-not-owner (err u105))
(define-constant err-invalid-description (err u106))

;; Data Variables
(define-data-var total-documents uint u0)
(define-data-var total-verifications uint u0)

;; Data Maps
;; Store document records with timestamp and owner
(define-map documents
  { document-hash: (buff 32) }
  {
    owner: principal,
    timestamp: uint,
    block-height: uint,
    description: (string-ascii 256),
    verification-count: uint,
    is-active: bool
  }
)

;; Track ownership claims
(define-map ownership-claims
  { document-hash: (buff 32), claimant: principal }
  {
    claimed-at: uint,
    claim-block: uint,
    status: (string-ascii 20)
  }
)

;; Store verification records
(define-map verifications
  { document-hash: (buff 32), verifier: principal }
  {
    verified-at: uint,
    verification-result: bool,
    notes: (string-ascii 256)
  }
)

;; Track user document count
(define-map user-documents
  { user: principal }
  { count: uint }
)

;; Document metadata for enhanced tracking
(define-map document-metadata
  { document-hash: (buff 32) }
  {
    category: (string-ascii 50),
    tags: (list 5 (string-ascii 30)),
    legal-jurisdiction: (string-ascii 50),
    retention-period: uint
  }
)

;; Read-only functions

;; Get document information
(define-read-only (get-document (document-hash (buff 32)))
  (ok (map-get? documents { document-hash: document-hash }))
)

;; Verify document existence and return details
(define-read-only (verify-document (document-hash (buff 32)))
  (match (map-get? documents { document-hash: document-hash })
    document-info (ok {
      exists: true,
      owner: (get owner document-info),
      timestamp: (get timestamp document-info),
      block-height: (get block-height document-info),
      description: (get description document-info),
      verification-count: (get verification-count document-info)
    })
    (ok { exists: false, owner: contract-owner, timestamp: u0, block-height: u0, description: "", verification-count: u0 })
  )
)

;; Get ownership claim details
(define-read-only (get-ownership-claim (document-hash (buff 32)) (claimant principal))
  (ok (map-get? ownership-claims { document-hash: document-hash, claimant: claimant }))
)

;; Get verification record
(define-read-only (get-verification (document-hash (buff 32)) (verifier principal))
  (ok (map-get? verifications { document-hash: document-hash, verifier: verifier }))
)

;; Get user's document count
(define-read-only (get-user-document-count (user principal))
  (ok (default-to { count: u0 } (map-get? user-documents { user: user })))
)

;; Get total documents registered
(define-read-only (get-total-documents)
  (ok (var-get total-documents))
)

;; Get total verifications performed
(define-read-only (get-total-verifications)
  (ok (var-get total-verifications))
)

;; Get document metadata
(define-read-only (get-document-metadata (document-hash (buff 32)))
  (ok (map-get? document-metadata { document-hash: document-hash }))
)

;; Check if document is active
(define-read-only (is-document-active (document-hash (buff 32)))
  (match (map-get? documents { document-hash: document-hash })
    document-info (ok (get is-active document-info))
    (ok false)
  )
)

;; Get legal evidence for document
(define-read-only (get-legal-evidence (document-hash (buff 32)))
  (match (map-get? documents { document-hash: document-hash })
    document-info (ok {
      document-hash: document-hash,
      owner: (get owner document-info),
      timestamp: (get timestamp document-info),
      block-height: (get block-height document-info),
      description: (get description document-info),
      verification-count: (get verification-count document-info),
      is-active: (get is-active document-info),
      chain: "Stacks Blockchain"
    })
    err-document-not-found
  )
)

;; Public functions

;; Register a new document hash
(define-public (register-document (document-hash (buff 32)) (description (string-ascii 256)))
  (let
    (
      (current-block-height stacks-block-height)
      (caller tx-sender)
    )
    ;; Validate inputs
    (asserts! (> (len document-hash) u0) err-invalid-hash)
    (asserts! (> (len description) u0) err-invalid-description)
    (asserts! (is-none (map-get? documents { document-hash: document-hash })) err-document-exists)
    
    ;; Store document record
    (map-set documents
      { document-hash: document-hash }
      {
        owner: caller,
        timestamp: burn-block-height,
        block-height: current-block-height,
        description: description,
        verification-count: u0,
        is-active: true
      }
    )
    
    ;; Update user document count
    (match (map-get? user-documents { user: caller })
      user-data (map-set user-documents
        { user: caller }
        { count: (+ (get count user-data) u1) }
      )
      (map-set user-documents
        { user: caller }
        { count: u1 }
      )
    )
    
    ;; Increment total documents
    (var-set total-documents (+ (var-get total-documents) u1))
    
    (ok { document-hash: document-hash, registered-at: current-block-height, owner: caller })
  )
)

;; Claim ownership of a document
(define-public (claim-ownership (document-hash (buff 32)))
  (let
    (
      (caller tx-sender)
      (claim-key { document-hash: document-hash, claimant: caller })
    )
    ;; Verify document exists
    (asserts! (is-some (map-get? documents { document-hash: document-hash })) err-document-not-found)
    ;; Ensure no existing claim by this user
    (asserts! (is-none (map-get? ownership-claims claim-key)) err-already-claimed)
    
    ;; Record ownership claim
    (map-set ownership-claims
      claim-key
      {
        claimed-at: burn-block-height,
        claim-block: stacks-block-height,
        status: "pending"
      }
    )
    
    (ok true)
  )
)

;; Perform third-party verification
(define-public (verify-document-authenticity (document-hash (buff 32)) (result bool) (notes (string-ascii 256)))
  (let
    (
      (caller tx-sender)
      (verification-key { document-hash: document-hash, verifier: caller })
    )
    ;; Verify document exists
    (asserts! (is-some (map-get? documents { document-hash: document-hash })) err-document-not-found)
    
    ;; Record verification
    (map-set verifications
      verification-key
      {
        verified-at: burn-block-height,
        verification-result: result,
        notes: notes
      }
    )
    
    ;; Update document verification count
    (match (map-get? documents { document-hash: document-hash })
      document-info (map-set documents
        { document-hash: document-hash }
        (merge document-info { verification-count: (+ (get verification-count document-info) u1) })
      )
      false
    )
    
    ;; Increment total verifications
    (var-set total-verifications (+ (var-get total-verifications) u1))
    
    (ok true)
  )
)

;; Update document metadata
(define-public (set-document-metadata 
    (document-hash (buff 32))
    (category (string-ascii 50))
    (tags (list 5 (string-ascii 30)))
    (legal-jurisdiction (string-ascii 50))
    (retention-period uint)
  )
  (let
    (
      (caller tx-sender)
    )
    ;; Verify document exists and caller is owner
    (match (map-get? documents { document-hash: document-hash })
      document-info (begin
        (asserts! (is-eq caller (get owner document-info)) err-not-owner)
        
        ;; Set metadata
        (map-set document-metadata
          { document-hash: document-hash }
          {
            category: category,
            tags: tags,
            legal-jurisdiction: legal-jurisdiction,
            retention-period: retention-period
          }
        )
        (ok true)
      )
      err-document-not-found
    )
  )
)

;; Deactivate a document (owner only)
(define-public (deactivate-document (document-hash (buff 32)))
  (let
    (
      (caller tx-sender)
    )
    ;; Verify document exists and caller is owner
    (match (map-get? documents { document-hash: document-hash })
      document-info (begin
        (asserts! (is-eq caller (get owner document-info)) err-not-owner)
        
        ;; Update document status
        (map-set documents
          { document-hash: document-hash }
          (merge document-info { is-active: false })
        )
        (ok true)
      )
      err-document-not-found
    )
  )
)

;; Reactivate a document (owner only)
(define-public (reactivate-document (document-hash (buff 32)))
  (let
    (
      (caller tx-sender)
    )
    ;; Verify document exists and caller is owner
    (match (map-get? documents { document-hash: document-hash })
      document-info (begin
        (asserts! (is-eq caller (get owner document-info)) err-not-owner)
        
        ;; Update document status
        (map-set documents
          { document-hash: document-hash }
          (merge document-info { is-active: true })
        )
        (ok true)
      )
      err-document-not-found
    )
  )
)

;; Transfer document ownership
(define-public (transfer-ownership (document-hash (buff 32)) (new-owner principal))
  (let
    (
      (caller tx-sender)
    )
    ;; Verify document exists and caller is current owner
    (match (map-get? documents { document-hash: document-hash })
      document-info (begin
        (asserts! (is-eq caller (get owner document-info)) err-not-owner)
        
        ;; Update ownership
        (map-set documents
          { document-hash: document-hash }
          (merge document-info { owner: new-owner })
        )
        
        ;; Update user document counts
        (match (map-get? user-documents { user: caller })
          old-owner-data (map-set user-documents
            { user: caller }
            { count: (- (get count old-owner-data) u1) }
          )
          false
        )
        
        (match (map-get? user-documents { user: new-owner })
          new-owner-data (map-set user-documents
            { user: new-owner }
            { count: (+ (get count new-owner-data) u1) }
          )
          (map-set user-documents
            { user: new-owner }
            { count: u1 }
          )
        )
        
        (ok true)
      )
      err-document-not-found
    )
  )
)

;; title: document-timestamp-anchor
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

