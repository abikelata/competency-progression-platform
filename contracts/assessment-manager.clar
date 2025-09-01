;; Competency-Based Progression Platform - Assessment Manager Contract
;; This contract handles assessment creation, execution, and result validation

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u501))
(define-constant ERR_INVALID_ASSESSMENT (err u502))
(define-constant ERR_INVALID_SUBMISSION (err u503))
(define-constant ERR_ASSESSMENT_CLOSED (err u504))
(define-constant ERR_ALREADY_SUBMITTED (err u505))
(define-constant ERR_INVALID_SCORE (err u506))
(define-constant ERR_INVALID_RUBRIC (err u507))

;; Data Variables
(define-data-var next-assessment-id uint u0)
(define-data-var next-submission-id uint u0)
(define-data-var assessment-fee uint u50) ;; Fee in micro-STX

;; Assessment definition with comprehensive metadata
(define-map assessments uint {
    assessment-id: uint,
    title: (string-ascii 100),
    description: (string-ascii 500),
    competency-id: uint,
    assessment-type: (string-ascii 20), ;; "quiz", "project", "peer-review", "practical", "portfolio"
    instructions: (string-ascii 1000),
    rubric-criteria: (string-ascii 1000),
    max-score: uint,
    passing-score: uint,
    time-limit: uint, ;; In minutes, 0 for no limit
    max-attempts: uint,
    due-date: uint,
    created-by: principal,
    created-at: uint,
    is-active: bool
})

;; Individual assessment submissions
(define-map submissions uint {
    submission-id: uint,
    assessment-id: uint,
    learner: principal,
    submission-content: (string-ascii 2000), ;; JSON or text content
    submitted-at: uint,
    attempt-number: uint,
    time-taken: uint, ;; In minutes
    status: (string-ascii 20), ;; "submitted", "graded", "under-review", "returned"
    is-final: bool
})

;; Assessment results and grades
(define-map assessment-results {submission-id: uint} {
    score: uint,
    feedback: (string-ascii 1000),
    graded-by: principal,
    graded-at: uint,
    rubric-scores: (string-ascii 500), ;; JSON of individual criterion scores
    is-passed: bool,
    recommendation: (string-ascii 500)
})

;; Peer review assignments
(define-map peer-reviews {submission-id: uint, reviewer: principal} {
    review-content: (string-ascii 1000),
    rating: uint, ;; 1-5 scale
    reviewed-at: uint,
    is-complete: bool
})

;; Assessment question banks for reusable content
(define-map question-banks uint {
    bank-id: uint,
    title: (string-ascii 100),
    subject-area: (string-ascii 50),
    questions: (string-ascii 2000), ;; JSON array of questions
    created-by: principal,
    created-at: uint,
    is-active: bool
})

;; Assessment analytics for performance tracking
(define-map assessment-analytics uint {
    assessment-id: uint,
    total-submissions: uint,
    average-score: uint,
    pass-rate: uint,
    average-time: uint,
    completion-rate: uint,
    last-updated: uint
})

;; Read-only functions

;; Get assessment details
(define-read-only (get-assessment (assessment-id uint))
    (map-get? assessments assessment-id)
)

;; Get submission details
(define-read-only (get-submission (submission-id uint))
    (map-get? submissions submission-id)
)

;; Get assessment results
(define-read-only (get-assessment-result (submission-id uint))
    (map-get? assessment-results {submission-id: submission-id})
)

;; Get learner's submission count for specific assessment
(define-read-only (get-learner-submission-count (learner principal) (assessment-id uint))
    u0 ;; Simplified - would implement proper counting in production
)

;; Get peer review details
(define-read-only (get-peer-review (submission-id uint) (reviewer principal))
    (map-get? peer-reviews {submission-id: submission-id, reviewer: reviewer})
)

;; Get assessment analytics
(define-read-only (get-assessment-analytics (assessment-id uint))
    (map-get? assessment-analytics assessment-id)
)

;; Check if assessment is still open
(define-read-only (is-assessment-open (assessment-id uint))
    (match (get-assessment assessment-id)
        assessment-data (and (get is-active assessment-data)
                            (< block-height (get due-date assessment-data)))
        false
    )
)

;; Get total number of assessments
(define-read-only (get-total-assessments)
    (var-get next-assessment-id)
)

;; Public functions

;; Create a new assessment
(define-public (create-assessment
    (title (string-ascii 100))
    (description (string-ascii 500))
    (competency-id uint)
    (assessment-type (string-ascii 20))
    (instructions (string-ascii 1000))
    (rubric-criteria (string-ascii 1000))
    (max-score uint)
    (passing-score uint)
    (time-limit uint)
    (max-attempts uint)
    (due-date uint)
)
    (let ((assessment-id (var-get next-assessment-id)))
        (asserts! (> max-score u0) ERR_INVALID_ASSESSMENT)
        (asserts! (<= passing-score max-score) ERR_INVALID_ASSESSMENT)
        (asserts! (> due-date block-height) ERR_INVALID_ASSESSMENT)
        (asserts! (> max-attempts u0) ERR_INVALID_ASSESSMENT)
        
        (map-set assessments assessment-id {
            assessment-id: assessment-id,
            title: title,
            description: description,
            competency-id: competency-id,
            assessment-type: assessment-type,
            instructions: instructions,
            rubric-criteria: rubric-criteria,
            max-score: max-score,
            passing-score: passing-score,
            time-limit: time-limit,
            max-attempts: max-attempts,
            due-date: due-date,
            created-by: tx-sender,
            created-at: block-height,
            is-active: true
        })
        
        ;; Initialize analytics
        (map-set assessment-analytics assessment-id {
            assessment-id: assessment-id,
            total-submissions: u0,
            average-score: u0,
            pass-rate: u0,
            average-time: u0,
            completion-rate: u0,
            last-updated: block-height
        })
        
        (var-set next-assessment-id (+ assessment-id u1))
        (ok assessment-id)
    )
)

;; Submit assessment response
(define-public (submit-assessment
    (assessment-id uint)
    (submission-content (string-ascii 2000))
    (time-taken uint)
)
    (let ((assessment (unwrap! (get-assessment assessment-id) ERR_INVALID_ASSESSMENT))
          (submission-id (var-get next-submission-id))
          (attempt-count (get-attempt-count tx-sender assessment-id)))
        
        (asserts! (is-assessment-open assessment-id) ERR_ASSESSMENT_CLOSED)
        (asserts! (< attempt-count (get max-attempts assessment)) ERR_ALREADY_SUBMITTED)
        (asserts! (or (is-eq (get time-limit assessment) u0) 
                     (<= time-taken (get time-limit assessment))) ERR_INVALID_SUBMISSION)
        
        (map-set submissions submission-id {
            submission-id: submission-id,
            assessment-id: assessment-id,
            learner: tx-sender,
            submission-content: submission-content,
            submitted-at: block-height,
            attempt-number: (+ attempt-count u1),
            time-taken: time-taken,
            status: "submitted",
            is-final: true
        })
        
        (var-set next-submission-id (+ submission-id u1))
        (try! (update-assessment-analytics assessment-id))
        (ok submission-id)
    )
)

;; Grade assessment submission
(define-public (grade-submission
    (submission-id uint)
    (score uint)
    (feedback (string-ascii 1000))
    (rubric-scores (string-ascii 500))
    (recommendation (string-ascii 500))
)
    (let ((submission (unwrap! (get-submission submission-id) ERR_INVALID_SUBMISSION))
          (assessment (unwrap! (get-assessment (get assessment-id submission)) ERR_INVALID_ASSESSMENT)))
        
        ;; Validate grader authorization
        (asserts! (is-eq tx-sender (get created-by assessment)) ERR_NOT_AUTHORIZED)
        (asserts! (<= score (get max-score assessment)) ERR_INVALID_SCORE)
        
        (let ((is-passed (>= score (get passing-score assessment))))
            (map-set assessment-results {submission-id: submission-id} {
                score: score,
                feedback: feedback,
                graded-by: tx-sender,
                graded-at: block-height,
                rubric-scores: rubric-scores,
                is-passed: is-passed,
                recommendation: recommendation
            })
            
            ;; Update submission status
            (map-set submissions submission-id
                (merge submission {status: "graded"})
            )
            
            (try! (update-assessment-analytics (get assessment-id submission)))
            (ok is-passed)
        )
    )
)

;; Submit peer review
(define-public (submit-peer-review
    (submission-id uint)
    (review-content (string-ascii 1000))
    (rating uint)
)
    (let ((submission (unwrap! (get-submission submission-id) ERR_INVALID_SUBMISSION)))
        (asserts! (and (> rating u0) (<= rating u5)) ERR_INVALID_SCORE)
        (asserts! (not (is-eq tx-sender (get learner submission))) ERR_NOT_AUTHORIZED)
        
        (map-set peer-reviews {submission-id: submission-id, reviewer: tx-sender} {
            review-content: review-content,
            rating: rating,
            reviewed-at: block-height,
            is-complete: true
        })
        
        (ok true)
    )
)

;; Create question bank
(define-public (create-question-bank
    (title (string-ascii 100))
    (subject-area (string-ascii 50))
    (questions (string-ascii 2000))
)
    (let ((bank-id (get-next-bank-id)))
        (map-set question-banks bank-id {
            bank-id: bank-id,
            title: title,
            subject-area: subject-area,
            questions: questions,
            created-by: tx-sender,
            created-at: block-height,
            is-active: true
        })
        
        (ok bank-id)
    )
)

;; Update assessment status
(define-public (update-assessment-status (assessment-id uint) (is-active bool))
    (let ((assessment (unwrap! (get-assessment assessment-id) ERR_INVALID_ASSESSMENT)))
        (asserts! (is-eq tx-sender (get created-by assessment)) ERR_NOT_AUTHORIZED)
        
        (map-set assessments assessment-id
            (merge assessment {is-active: is-active})
        )
        
        (ok true)
    )
)

;; Extend assessment deadline
(define-public (extend-deadline (assessment-id uint) (new-due-date uint))
    (let ((assessment (unwrap! (get-assessment assessment-id) ERR_INVALID_ASSESSMENT)))
        (asserts! (is-eq tx-sender (get created-by assessment)) ERR_NOT_AUTHORIZED)
        (asserts! (> new-due-date block-height) ERR_INVALID_ASSESSMENT)
        
        (map-set assessments assessment-id
            (merge assessment {due-date: new-due-date})
        )
        
        (ok true)
    )
)

;; Private helper functions

;; Get attempt count for a learner on specific assessment
(define-private (get-attempt-count (learner principal) (assessment-id uint))
    ;; Simplified - would implement proper counting in production
    u0
)

;; Get next question bank ID
(define-private (get-next-bank-id)
    u1
)

;; Update assessment analytics
(define-private (update-assessment-analytics (assessment-id uint))
    (match (get-assessment-analytics assessment-id)
        current-analytics 
        (let ((new-total (+ (get total-submissions current-analytics) u1)))
            (map-set assessment-analytics assessment-id
                (merge current-analytics {
                    total-submissions: new-total,
                    last-updated: block-height
                })
            )
            (ok true)
        )
        (err u0)
    )
)

;; Generate assessment report
(define-public (generate-assessment-report (assessment-id uint))
    (let ((analytics (unwrap! (get-assessment-analytics assessment-id) ERR_INVALID_ASSESSMENT))
          (assessment (unwrap! (get-assessment assessment-id) ERR_INVALID_ASSESSMENT)))
        
        ;; Return comprehensive assessment data as a response
        (ok true) ;; Simplified return
    )
)
