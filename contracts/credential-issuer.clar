;; Competency-Based Progression Platform - Credential Issuer Contract
;; This contract manages digital credential issuance, verification, and blockchain-based certificates

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u601))
(define-constant ERR_INVALID_CREDENTIAL (err u602))
(define-constant ERR_CREDENTIAL_EXISTS (err u603))
(define-constant ERR_INVALID_ISSUER (err u604))
(define-constant ERR_CREDENTIAL_REVOKED (err u605))
(define-constant ERR_INVALID_TEMPLATE (err u606))
(define-constant ERR_INSUFFICIENT_COMPETENCIES (err u607))

;; Data Variables
(define-data-var next-credential-id uint u0)
(define-data-var next-template-id uint u0)
(define-data-var next-badge-id uint u0)
(define-data-var issuance-fee uint u200) ;; Fee in micro-STX

;; Credential types and levels
(define-map credential-types (string-ascii 30) {
    type-name: (string-ascii 30),
    description: (string-ascii 200),
    min-competencies: uint,
    validity-period: uint, ;; In blocks
    is-active: bool
})

;; Digital credential records
(define-map credentials uint {
    credential-id: uint,
    holder: principal,
    issuer: principal,
    credential-type: (string-ascii 30),
    title: (string-ascii 100),
    description: (string-ascii 500),
    competencies: (list 20 uint), ;; List of competency IDs
    issue-date: uint,
    expiry-date: (optional uint),
    verification-hash: (string-ascii 64), ;; SHA256 hash for verification
    metadata: (string-ascii 1000), ;; JSON metadata
    is-revoked: bool,
    revocation-reason: (optional (string-ascii 200))
})

;; Credential templates for standardized issuance
(define-map credential-templates uint {
    template-id: uint,
    name: (string-ascii 100),
    credential-type: (string-ascii 30),
    required-competencies: (list 20 uint),
    min-score-threshold: uint,
    template-design: (string-ascii 1000), ;; JSON design specification
    created-by: principal,
    created-at: uint,
    is-active: bool
})

;; Digital badges for micro-credentials
(define-map digital-badges uint {
    badge-id: uint,
    name: (string-ascii 100),
    description: (string-ascii 300),
    image-url: (string-ascii 200),
    criteria: (string-ascii 500),
    issuer: principal,
    created-at: uint,
    total-issued: uint,
    is-active: bool
})

;; Badge issuance records
(define-map badge-issuances {badge-id: uint, holder: principal} {
    issued-date: uint,
    evidence-url: (optional (string-ascii 200)),
    verification-code: (string-ascii 32),
    is-verified: bool
})

;; Employer verification records
(define-map employer-verifications {credential-id: uint, employer: principal} {
    verified-date: uint,
    verification-status: (string-ascii 20), ;; "verified", "pending", "invalid"
    notes: (string-ascii 500),
    verifier: principal
})

;; Authorized credential issuers
(define-map authorized-issuers principal {
    issuer-name: (string-ascii 100),
    accreditation-level: uint, ;; 1-5 trust level
    specializations: (list 10 (string-ascii 50)),
    contact-info: (string-ascii 200),
    authorized-at: uint,
    total-issued: uint,
    is-active: bool
})

;; Skill verification blockchain
(define-map skill-verifications {holder: principal, skill: (string-ascii 50)} {
    proficiency-level: uint, ;; 1-10 scale
    verified-by: (list 5 principal), ;; List of verifiers
    evidence-links: (list 5 (string-ascii 200)),
    last-verified: uint,
    verification-count: uint
})

;; Read-only functions

;; Get credential details
(define-read-only (get-credential (credential-id uint))
    (map-get? credentials credential-id)
)

;; Verify credential authenticity
(define-read-only (verify-credential (credential-id uint) (verification-hash (string-ascii 64)))
    (match (get-credential credential-id)
        credential-data (and 
                            (is-eq (get verification-hash credential-data) verification-hash)
                            (not (get is-revoked credential-data))
                            (or (is-none (get expiry-date credential-data))
                                (< block-height (unwrap-panic (get expiry-date credential-data))))
                        )
        false
    )
)

;; Get credential template
(define-read-only (get-credential-template (template-id uint))
    (map-get? credential-templates template-id)
)

;; Get digital badge details
(define-read-only (get-digital-badge (badge-id uint))
    (map-get? digital-badges badge-id)
)

;; Check badge issuance to holder
(define-read-only (get-badge-issuance (badge-id uint) (holder principal))
    (map-get? badge-issuances {badge-id: badge-id, holder: holder})
)

;; Get issuer details
(define-read-only (get-issuer-info (issuer principal))
    (map-get? authorized-issuers issuer)
)

;; Get employer verification
(define-read-only (get-employer-verification (credential-id uint) (employer principal))
    (map-get? employer-verifications {credential-id: credential-id, employer: employer})
)

;; Check if issuer is authorized
(define-read-only (is-authorized-issuer (issuer principal))
    (match (get-issuer-info issuer)
        issuer-data (get is-active issuer-data)
        false
    )
)

;; Get holder's credentials count (simplified)
(define-read-only (get-holder-credential-count (holder principal))
    u0 ;; Simplified implementation
)

;; Get skill verification status
(define-read-only (get-skill-verification (holder principal) (skill (string-ascii 50)))
    (map-get? skill-verifications {holder: holder, skill: skill})
)

;; Public functions

;; Issue a new digital credential
(define-public (issue-credential
    (holder principal)
    (credential-type (string-ascii 30))
    (title (string-ascii 100))
    (description (string-ascii 500))
    (competencies (list 20 uint))
    (expiry-blocks (optional uint))
    (metadata (string-ascii 1000))
)
    (let ((credential-id (var-get next-credential-id))
          (verification-hash (generate-verification-hash holder credential-id))
          (expiry-date (match expiry-blocks
                           blocks (some (+ block-height blocks))
                           none)))
        
        (asserts! (is-authorized-issuer tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (> (len competencies) u0) ERR_INSUFFICIENT_COMPETENCIES)
        
        ;; Verify credential type exists
        (asserts! (is-some (map-get? credential-types credential-type)) ERR_INVALID_CREDENTIAL)
        
        (map-set credentials credential-id {
            credential-id: credential-id,
            holder: holder,
            issuer: tx-sender,
            credential-type: credential-type,
            title: title,
            description: description,
            competencies: competencies,
            issue-date: block-height,
            expiry-date: expiry-date,
            verification-hash: verification-hash,
            metadata: metadata,
            is-revoked: false,
            revocation-reason: none
        })
        
        ;; Update issuer statistics
        (try! (update-issuer-stats tx-sender))
        
        (var-set next-credential-id (+ credential-id u1))
        (ok credential-id)
    )
)

;; Create credential template
(define-public (create-credential-template
    (name (string-ascii 100))
    (credential-type (string-ascii 30))
    (required-competencies (list 20 uint))
    (min-score-threshold uint)
    (template-design (string-ascii 1000))
)
    (let ((template-id (var-get next-template-id)))
        (asserts! (is-authorized-issuer tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (> (len required-competencies) u0) ERR_INSUFFICIENT_COMPETENCIES)
        (asserts! (<= min-score-threshold u100) ERR_INVALID_TEMPLATE)
        
        (map-set credential-templates template-id {
            template-id: template-id,
            name: name,
            credential-type: credential-type,
            required-competencies: required-competencies,
            min-score-threshold: min-score-threshold,
            template-design: template-design,
            created-by: tx-sender,
            created-at: block-height,
            is-active: true
        })
        
        (var-set next-template-id (+ template-id u1))
        (ok template-id)
    )
)

;; Issue credential from template
(define-public (issue-from-template
    (template-id uint)
    (holder principal)
    (title (string-ascii 100))
    (metadata (string-ascii 1000))
)
    (let ((template (unwrap! (get-credential-template template-id) ERR_INVALID_TEMPLATE)))
        (asserts! (is-eq tx-sender (get created-by template)) ERR_NOT_AUTHORIZED)
        (asserts! (get is-active template) ERR_INVALID_TEMPLATE)
        
        (issue-credential
            holder
            (get credential-type template)
            title
            (get name template)
            (get required-competencies template)
            none
            metadata
        )
    )
)

;; Create digital badge
(define-public (create-digital-badge
    (name (string-ascii 100))
    (description (string-ascii 300))
    (image-url (string-ascii 200))
    (criteria (string-ascii 500))
)
    (let ((badge-id (var-get next-badge-id)))
        (asserts! (is-authorized-issuer tx-sender) ERR_NOT_AUTHORIZED)
        
        (map-set digital-badges badge-id {
            badge-id: badge-id,
            name: name,
            description: description,
            image-url: image-url,
            criteria: criteria,
            issuer: tx-sender,
            created-at: block-height,
            total-issued: u0,
            is-active: true
        })
        
        (var-set next-badge-id (+ badge-id u1))
        (ok badge-id)
    )
)

;; Issue digital badge to holder
(define-public (issue-badge
    (badge-id uint)
    (holder principal)
    (evidence-url (optional (string-ascii 200)))
)
    (let ((badge (unwrap! (get-digital-badge badge-id) ERR_INVALID_CREDENTIAL))
          (verification-code (generate-badge-code badge-id holder)))
        
        (asserts! (is-eq tx-sender (get issuer badge)) ERR_NOT_AUTHORIZED)
        (asserts! (get is-active badge) ERR_INVALID_CREDENTIAL)
        
        ;; Check if already issued to this holder
        (asserts! (is-none (get-badge-issuance badge-id holder)) ERR_CREDENTIAL_EXISTS)
        
        (map-set badge-issuances {badge-id: badge-id, holder: holder} {
            issued-date: block-height,
            evidence-url: evidence-url,
            verification-code: verification-code,
            is-verified: true
        })
        
        ;; Update badge statistics
        (map-set digital-badges badge-id
            (merge badge {total-issued: (+ (get total-issued badge) u1)})
        )
        
        (ok verification-code)
    )
)

;; Revoke credential
(define-public (revoke-credential (credential-id uint) (reason (string-ascii 200)))
    (let ((credential (unwrap! (get-credential credential-id) ERR_INVALID_CREDENTIAL)))
        (asserts! (is-eq tx-sender (get issuer credential)) ERR_NOT_AUTHORIZED)
        (asserts! (not (get is-revoked credential)) ERR_CREDENTIAL_REVOKED)
        
        (map-set credentials credential-id
            (merge credential {
                is-revoked: true,
                revocation-reason: (some reason)
            })
        )
        
        (ok true)
    )
)

;; Employer verification of credential
(define-public (verify-for-employer
    (credential-id uint)
    (verification-status (string-ascii 20))
    (notes (string-ascii 500))
)
    (let ((credential (unwrap! (get-credential credential-id) ERR_INVALID_CREDENTIAL)))
        ;; Only allow if credential is valid and not revoked
        (asserts! (not (get is-revoked credential)) ERR_CREDENTIAL_REVOKED)
        
        (map-set employer-verifications {credential-id: credential-id, employer: tx-sender} {
            verified-date: block-height,
            verification-status: verification-status,
            notes: notes,
            verifier: tx-sender
        })
        
        (ok true)
    )
)

;; Authorize credential issuer (only contract owner)
(define-public (authorize-issuer
    (issuer principal)
    (issuer-name (string-ascii 100))
    (accreditation-level uint)
    (specializations (list 10 (string-ascii 50)))
    (contact-info (string-ascii 200))
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (asserts! (and (> accreditation-level u0) (<= accreditation-level u5)) ERR_INVALID_ISSUER)
        
        (map-set authorized-issuers issuer {
            issuer-name: issuer-name,
            accreditation-level: accreditation-level,
            specializations: specializations,
            contact-info: contact-info,
            authorized-at: block-height,
            total-issued: u0,
            is-active: true
        })
        
        (ok true)
    )
)

;; Register credential type
(define-public (register-credential-type
    (type-name (string-ascii 30))
    (description (string-ascii 200))
    (min-competencies uint)
    (validity-period uint)
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (asserts! (> min-competencies u0) ERR_INVALID_CREDENTIAL)
        
        (map-set credential-types type-name {
            type-name: type-name,
            description: description,
            min-competencies: min-competencies,
            validity-period: validity-period,
            is-active: true
        })
        
        (ok true)
    )
)

;; Verify skill with evidence
(define-public (verify-skill
    (holder principal)
    (skill (string-ascii 50))
    (proficiency-level uint)
    (evidence-link (string-ascii 200))
)
    (let ((current-verification (get-skill-verification holder skill)))
        (asserts! (and (> proficiency-level u0) (<= proficiency-level u10)) ERR_INVALID_CREDENTIAL)
        
        (match current-verification
            existing-data 
            ;; Update existing verification
            (let ((new-verifiers (unwrap! (as-max-len? 
                                             (append (get verified-by existing-data) tx-sender) 
                                             u5) 
                                          (err u0)))
                  (new-evidence (unwrap! (as-max-len? 
                                            (append (get evidence-links existing-data) evidence-link) 
                                            u5) 
                                         (err u0))))
                (map-set skill-verifications {holder: holder, skill: skill}
                    (merge existing-data {
                        proficiency-level: proficiency-level,
                        verified-by: new-verifiers,
                        evidence-links: new-evidence,
                        last-verified: block-height,
                        verification-count: (+ (get verification-count existing-data) u1)
                    })
                )
                (ok true)
            )
            ;; Create new verification
            (begin
                (map-set skill-verifications {holder: holder, skill: skill} {
                    proficiency-level: proficiency-level,
                    verified-by: (list tx-sender),
                    evidence-links: (list evidence-link),
                    last-verified: block-height,
                    verification-count: u1
                })
                (ok true)
            )
        )
    )
)

;; Private helper functions

;; Generate verification hash (simplified)
(define-private (generate-verification-hash (holder principal) (credential-id uint))
    ;; Simplified hash generation - would use proper cryptographic hash in production
    "simplified-hash-placeholder"
)

;; Generate badge verification code
(define-private (generate-badge-code (badge-id uint) (holder principal))
    "badge-verification-code"
)

;; Update issuer statistics
(define-private (update-issuer-stats (issuer principal))
    (match (get-issuer-info issuer)
        issuer-data 
        (begin
            (map-set authorized-issuers issuer
                (merge issuer-data {
                    total-issued: (+ (get total-issued issuer-data) u1)
                })
            )
            (ok true)
        )
        (err u0)
    )
)

;; Issue single credential (helper for batch operations)
(define-public (issue-single-credential
    (holder principal)
    (credential-type (string-ascii 30))
    (title (string-ascii 100))
    (competencies (list 20 uint))
)
    (issue-credential
        holder
        credential-type
        title
        "Batch issued credential"
        competencies
        none
        "{}"
    )
)
