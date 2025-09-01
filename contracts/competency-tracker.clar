;; Competency-Based Progression Platform - Core Competency Tracker Contract
;; This contract manages competency definitions, learner progress, and skill pathways

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_INVALID_COMPETENCY (err u402))
(define-constant ERR_INVALID_LEARNER (err u403))
(define-constant ERR_COMPETENCY_EXISTS (err u404))
(define-constant ERR_INVALID_PROGRESS (err u405))
(define-constant ERR_PREREQUISITE_NOT_MET (err u406))
(define-constant ERR_INVALID_LEVEL (err u407))

;; Data Variables
(define-data-var next-competency-id uint u0)
(define-data-var next-pathway-id uint u0)
(define-data-var platform-fee uint u100) ;; Fee in micro-STX
(define-data-var total-learners uint u0)

;; Data Maps

;; Competency definition with metadata
(define-map competencies uint {
    id: uint,
    name: (string-ascii 100),
    description: (string-ascii 500),
    category: (string-ascii 50),
    difficulty-level: uint, ;; 1-5 scale
    credit-hours: uint,
    prerequisites: (list 10 uint), ;; List of prerequisite competency IDs
    learning-outcomes: (string-ascii 1000),
    created-by: principal,
    created-at: uint,
    is-active: bool
})

;; Learner profile and enrollment data
(define-map learners principal {
    learner-id: uint,
    name: (string-ascii 100),
    email: (string-ascii 100),
    institution: (string-ascii 100),
    enrollment-date: uint,
    total-credits: uint,
    level: uint, ;; 1-10 progression level
    is-active: bool
})

;; Individual learner progress on specific competencies
(define-map learner-competency-progress {learner: principal, competency-id: uint} {
    status: (string-ascii 20), ;; "not-started", "in-progress", "completed", "mastered"
    progress-percentage: uint, ;; 0-100
    start-date: uint,
    completion-date: (optional uint),
    attempts: uint,
    current-score: uint, ;; 0-100
    time-spent: uint, ;; In minutes
    last-activity: uint
})

;; Learning pathways - curated sequences of competencies
(define-map learning-pathways uint {
    pathway-id: uint,
    name: (string-ascii 100),
    description: (string-ascii 500),
    competency-sequence: (list 20 uint), ;; Ordered list of competency IDs
    estimated-duration: uint, ;; In hours
    target-audience: (string-ascii 100),
    created-by: principal,
    created-at: uint,
    is-active: bool
})

;; Learner pathway enrollment
(define-map learner-pathways {learner: principal, pathway-id: uint} {
    enrolled-date: uint,
    current-position: uint, ;; Current competency index in sequence
    completion-percentage: uint,
    estimated-completion: uint,
    is-active: bool
})

;; Institution management
(define-map authorized-institutions principal {
    name: (string-ascii 100),
    contact-email: (string-ascii 100),
    accreditation-level: uint,
    authorized-at: uint,
    is-active: bool
})

;; Competency categories for organization
(define-map competency-categories (string-ascii 50) {
    name: (string-ascii 50),
    description: (string-ascii 200),
    parent-category: (optional (string-ascii 50)),
    created-at: uint,
    is-active: bool
})

;; Read-only functions

;; Get competency details by ID
(define-read-only (get-competency (competency-id uint))
    (map-get? competencies competency-id)
)

;; Get learner profile
(define-read-only (get-learner (learner principal))
    (map-get? learners learner)
)

;; Get learner's progress on specific competency
(define-read-only (get-learner-progress (learner principal) (competency-id uint))
    (map-get? learner-competency-progress {learner: learner, competency-id: competency-id})
)

;; Get learning pathway details
(define-read-only (get-learning-pathway (pathway-id uint))
    (map-get? learning-pathways pathway-id)
)

;; Check if learner is enrolled in pathway
(define-read-only (get-learner-pathway-status (learner principal) (pathway-id uint))
    (map-get? learner-pathways {learner: learner, pathway-id: pathway-id})
)

;; Check if institution is authorized
(define-read-only (is-authorized-institution (institution principal))
    (match (map-get? authorized-institutions institution)
        auth-data (get is-active auth-data)
        false
    )
)

;; Get total number of competencies
(define-read-only (get-total-competencies)
    (var-get next-competency-id)
)

;; Get total number of learners
(define-read-only (get-total-learners)
    (var-get total-learners)
)

;; Check prerequisites completion
(define-read-only (check-prerequisites (learner principal) (prerequisites (list 10 uint)))
    (let ((all-completed (map check-single-prerequisite prerequisites)))
        (is-eq (len (filter is-true all-completed)) (len prerequisites))
    )
)

(define-private (check-single-prerequisite (competency-id uint))
    (match (get-learner-progress tx-sender competency-id)
        progress-data (or (is-eq (get status progress-data) "completed")
                         (is-eq (get status progress-data) "mastered"))
        false
    )
)

(define-private (is-true (value bool))
    value
)

;; Public functions

;; Register a new competency (only authorized institutions)
(define-public (register-competency 
    (name (string-ascii 100))
    (description (string-ascii 500))
    (category (string-ascii 50))
    (difficulty-level uint)
    (credit-hours uint)
    (prerequisites (list 10 uint))
    (learning-outcomes (string-ascii 1000))
)
    (let ((competency-id (var-get next-competency-id)))
        (asserts! (is-authorized-institution tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (and (> difficulty-level u0) (<= difficulty-level u5)) ERR_INVALID_LEVEL)
        (asserts! (> credit-hours u0) ERR_INVALID_COMPETENCY)
        
        (map-set competencies competency-id {
            id: competency-id,
            name: name,
            description: description,
            category: category,
            difficulty-level: difficulty-level,
            credit-hours: credit-hours,
            prerequisites: prerequisites,
            learning-outcomes: learning-outcomes,
            created-by: tx-sender,
            created-at: block-height,
            is-active: true
        })
        
        (var-set next-competency-id (+ competency-id u1))
        (ok competency-id)
    )
)

;; Register a new learner
(define-public (register-learner 
    (name (string-ascii 100))
    (email (string-ascii 100))
    (institution (string-ascii 100))
)
    (let ((learner-count (var-get total-learners)))
        (asserts! (is-none (map-get? learners tx-sender)) ERR_INVALID_LEARNER)
        
        (map-set learners tx-sender {
            learner-id: learner-count,
            name: name,
            email: email,
            institution: institution,
            enrollment-date: block-height,
            total-credits: u0,
            level: u1,
            is-active: true
        })
        
        (var-set total-learners (+ learner-count u1))
        (ok learner-count)
    )
)

;; Start learning a competency
(define-public (start-competency (competency-id uint))
    (let ((competency (unwrap! (get-competency competency-id) ERR_INVALID_COMPETENCY))
          (learner-data (unwrap! (get-learner tx-sender) ERR_INVALID_LEARNER))
          (prerequisites (get prerequisites competency)))
        
        (asserts! (get is-active competency) ERR_INVALID_COMPETENCY)
        (asserts! (get is-active learner-data) ERR_INVALID_LEARNER)
        (asserts! (check-prerequisites tx-sender prerequisites) ERR_PREREQUISITE_NOT_MET)
        
        (map-set learner-competency-progress 
            {learner: tx-sender, competency-id: competency-id}
            {
                status: "in-progress",
                progress-percentage: u0,
                start-date: block-height,
                completion-date: none,
                attempts: u1,
                current-score: u0,
                time-spent: u0,
                last-activity: block-height
            }
        )
        
        (ok true)
    )
)

;; Update learner progress
(define-public (update-progress 
    (learner principal)
    (competency-id uint)
    (progress-percentage uint)
    (score uint)
    (time-spent uint)
)
    (let ((current-progress (unwrap! (get-learner-progress learner competency-id) ERR_INVALID_PROGRESS))
          (competency (unwrap! (get-competency competency-id) ERR_INVALID_COMPETENCY)))
        
        (asserts! (is-authorized-institution tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (<= progress-percentage u100) ERR_INVALID_PROGRESS)
        (asserts! (<= score u100) ERR_INVALID_PROGRESS)
        
        (let ((new-status (if (>= progress-percentage u100)
                            (if (>= score u90) "mastered" "completed")
                            "in-progress"))
              (completion-date (if (>= progress-percentage u100) (some block-height) none)))
            
            (map-set learner-competency-progress 
                {learner: learner, competency-id: competency-id}
                (merge current-progress {
                    status: new-status,
                    progress-percentage: progress-percentage,
                    completion-date: completion-date,
                    current-score: score,
                    time-spent: (+ (get time-spent current-progress) time-spent),
                    last-activity: block-height
                })
            )
            
            ;; Update learner credits if completed
            (if (>= progress-percentage u100)
                (update-learner-credits learner (get credit-hours competency))
                (ok true)
            )
        )
    )
)

;; Create learning pathway
(define-public (create-learning-pathway
    (name (string-ascii 100))
    (description (string-ascii 500))
    (competency-sequence (list 20 uint))
    (estimated-duration uint)
    (target-audience (string-ascii 100))
)
    (let ((pathway-id (var-get next-pathway-id)))
        (asserts! (is-authorized-institution tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (> (len competency-sequence) u0) ERR_INVALID_COMPETENCY)
        
        (map-set learning-pathways pathway-id {
            pathway-id: pathway-id,
            name: name,
            description: description,
            competency-sequence: competency-sequence,
            estimated-duration: estimated-duration,
            target-audience: target-audience,
            created-by: tx-sender,
            created-at: block-height,
            is-active: true
        })
        
        (var-set next-pathway-id (+ pathway-id u1))
        (ok pathway-id)
    )
)

;; Enroll in learning pathway
(define-public (enroll-in-pathway (pathway-id uint))
    (let ((pathway (unwrap! (get-learning-pathway pathway-id) ERR_INVALID_COMPETENCY))
          (learner-data (unwrap! (get-learner tx-sender) ERR_INVALID_LEARNER)))
        
        (asserts! (get is-active pathway) ERR_INVALID_COMPETENCY)
        (asserts! (get is-active learner-data) ERR_INVALID_LEARNER)
        
        (map-set learner-pathways
            {learner: tx-sender, pathway-id: pathway-id}
            {
                enrolled-date: block-height,
                current-position: u0,
                completion-percentage: u0,
                estimated-completion: (+ block-height (get estimated-duration pathway)),
                is-active: true
            }
        )
        
        (ok true)
    )
)

;; Authorize institution (only contract owner)
(define-public (authorize-institution 
    (institution principal)
    (name (string-ascii 100))
    (contact-email (string-ascii 100))
    (accreditation-level uint)
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        
        (map-set authorized-institutions institution {
            name: name,
            contact-email: contact-email,
            accreditation-level: accreditation-level,
            authorized-at: block-height,
            is-active: true
        })
        
        (ok true)
    )
)

;; Private functions

;; Update learner's total credits
(define-private (update-learner-credits (learner principal) (credits uint))
    (match (get-learner learner)
        learner-data 
        (let ((new-credits (+ (get total-credits learner-data) credits))
              (new-level (calculate-level new-credits)))
            (map-set learners learner
                (merge learner-data {
                    total-credits: new-credits,
                    level: new-level
                })
            )
            (ok true)
        )
        ERR_INVALID_LEARNER
    )
)

;; Calculate learner level based on credits
(define-private (calculate-level (credits uint))
    (if (>= credits u200) u10
        (if (>= credits u180) u9
            (if (>= credits u160) u8
                (if (>= credits u140) u7
                    (if (>= credits u120) u6
                        (if (>= credits u100) u5
                            (if (>= credits u80) u4
                                (if (>= credits u60) u3
                                    (if (>= credits u40) u2
                                        u1
                                    )
                                )
                            )
                        )
                    )
                )
            )
        )
    )
)
