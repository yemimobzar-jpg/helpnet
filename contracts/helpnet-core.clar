;; HelpNet - Blockchain Volunteer Reputation System
;; A decentralized system for certifying relief efforts and building volunteer reputation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-not-verified (err u105))
(define-constant err-mission-closed (err u106))
(define-constant err-already-certified (err u107))
(define-constant err-insufficient-reputation (err u108))

;; Reputation level thresholds
(define-constant level-bronze u100)
(define-constant level-silver u500)
(define-constant level-gold u1500)
(define-constant level-platinum u5000)

;; Points awarded for different activities
(define-constant points-mission-complete u50)
(define-constant points-emergency-response u100)
(define-constant points-leadership-role u75)
(define-constant points-training-complete u25)

;; Data Variables
(define-data-var organization-nonce uint u0)
(define-data-var volunteer-nonce uint u0)
(define-data-var mission-nonce uint u0)
(define-data-var certification-nonce uint u0)
(define-data-var total-organizations uint u0)
(define-data-var total-volunteers uint u0)
(define-data-var total-missions uint u0)
(define-data-var total-certifications uint u0)

;; Data Maps

;; Organization registry
(define-map organizations
  { org-id: uint }
  {
    name: (string-ascii 100),
    admin: principal,
    verified: bool,
    registration-block: uint,
    total-missions: uint,
    total-certifications: uint,
    active: bool
  }
)

;; Organization lookup by principal
(define-map organization-by-principal
  { admin: principal }
  { org-id: uint }
)

;; Volunteer profiles
(define-map volunteers
  { volunteer-id: uint }
  {
    wallet: principal,
    name: (string-ascii 100),
    registration-block: uint,
    reputation-score: uint,
    total-missions: uint,
    total-hours: uint,
    active: bool,
    level: (string-ascii 20)
  }
)

;; Volunteer lookup by principal
(define-map volunteer-by-principal
  { wallet: principal }
  { volunteer-id: uint }
)

;; Relief missions
(define-map missions
  { mission-id: uint }
  {
    org-id: uint,
    title: (string-ascii 200),
    description: (string-ascii 500),
    location: (string-ascii 100),
    start-block: uint,
    end-block: uint,
    mission-type: (string-ascii 50),
    points-value: uint,
    volunteers-needed: uint,
    volunteers-enrolled: uint,
    status: (string-ascii 20),
    emergency: bool
  }
)

;; Volunteer certifications for completed missions
(define-map certifications
  { cert-id: uint }
  {
    mission-id: uint,
    volunteer-id: uint,
    org-id: uint,
    hours-contributed: uint,
    points-awarded: uint,
    certification-block: uint,
    role: (string-ascii 50),
    verified: bool,
    notes: (string-ascii 300)
  }
)

;; Track volunteer participation in missions
(define-map volunteer-mission-participation
  { volunteer-id: uint, mission-id: uint }
  { certified: bool, cert-id: uint }
)

;; Track mission certifications count
(define-map mission-certifications-count
  { mission-id: uint }
  { count: uint }
)

;; Volunteer achievements/badges
(define-map volunteer-achievements
  { volunteer-id: uint, achievement-type: (string-ascii 50) }
  { earned-block: uint, description: (string-ascii 200) }
)

;; Private Functions

;; Calculate volunteer level based on reputation score
(define-private (calculate-level (score uint))
  (if (>= score level-platinum)
    "platinum"
    (if (>= score level-gold)
      "gold"
      (if (>= score level-silver)
        "silver"
        (if (>= score level-bronze)
          "bronze"
          "beginner"
        )
      )
    )
  )
)

;; Validate string is not empty
(define-private (is-valid-string (str (string-ascii 500)))
  (> (len str) u0)
)

;; Check if organization is verified
(define-private (is-org-verified (org-id uint))
  (match (map-get? organizations { org-id: org-id })
    org (get verified org)
    false
  )
)

;; Public Functions - Organization Management

;; Register a new relief organization
(define-public (register-organization (name (string-ascii 100)))
  (let
    (
      (new-org-id (+ (var-get organization-nonce) u1))
      (caller tx-sender)
    )
    (asserts! (is-valid-string name) err-invalid-input)
    (asserts! (is-none (map-get? organization-by-principal { admin: caller })) err-already-exists)
    
    (map-set organizations
      { org-id: new-org-id }
      {
        name: name,
        admin: caller,
        verified: false,
        registration-block: stacks-block-height,
        total-missions: u0,
        total-certifications: u0,
        active: true
      }
    )
    
    (map-set organization-by-principal
      { admin: caller }
      { org-id: new-org-id }
    )
    
    (var-set organization-nonce new-org-id)
    (var-set total-organizations (+ (var-get total-organizations) u1))
    (ok new-org-id)
  )
)

;; Verify an organization (admin only)
(define-public (verify-organization (org-id uint))
  (let
    (
      (org (unwrap! (map-get? organizations { org-id: org-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set organizations
      { org-id: org-id }
      (merge org { verified: true })
    )
    (ok true)
  )
)

;; Deactivate an organization
(define-public (deactivate-organization (org-id uint))
  (let
    (
      (org (unwrap! (map-get? organizations { org-id: org-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get admin org)) (is-eq tx-sender contract-owner)) err-unauthorized)
    
    (map-set organizations
      { org-id: org-id }
      (merge org { active: false })
    )
    (ok true)
  )
)

;; Public Functions - Volunteer Management

;; Register as a volunteer
(define-public (register-volunteer (name (string-ascii 100)))
  (let
    (
      (new-volunteer-id (+ (var-get volunteer-nonce) u1))
      (caller tx-sender)
    )
    (asserts! (is-valid-string name) err-invalid-input)
    (asserts! (is-none (map-get? volunteer-by-principal { wallet: caller })) err-already-exists)
    
    (map-set volunteers
      { volunteer-id: new-volunteer-id }
      {
        wallet: caller,
        name: name,
        registration-block: stacks-block-height,
        reputation-score: u0,
        total-missions: u0,
        total-hours: u0,
        active: true,
        level: "beginner"
      }
    )
    
    (map-set volunteer-by-principal
      { wallet: caller }
      { volunteer-id: new-volunteer-id }
    )
    
    (var-set volunteer-nonce new-volunteer-id)
    (var-set total-volunteers (+ (var-get total-volunteers) u1))
    (ok new-volunteer-id)
  )
)

;; Update volunteer profile
(define-public (update-volunteer-profile (name (string-ascii 100)))
  (let
    (
      (caller tx-sender)
      (volunteer-lookup (unwrap! (map-get? volunteer-by-principal { wallet: caller }) err-not-found))
      (volunteer-id (get volunteer-id volunteer-lookup))
      (volunteer (unwrap! (map-get? volunteers { volunteer-id: volunteer-id }) err-not-found))
    )
    (asserts! (is-valid-string name) err-invalid-input)
    
    (map-set volunteers
      { volunteer-id: volunteer-id }
      (merge volunteer { name: name })
    )
    (ok true)
  )
)

;; Deactivate volunteer account
(define-public (deactivate-volunteer)
  (let
    (
      (caller tx-sender)
      (volunteer-lookup (unwrap! (map-get? volunteer-by-principal { wallet: caller }) err-not-found))
      (volunteer-id (get volunteer-id volunteer-lookup))
      (volunteer (unwrap! (map-get? volunteers { volunteer-id: volunteer-id }) err-not-found))
    )
    (map-set volunteers
      { volunteer-id: volunteer-id }
      (merge volunteer { active: false })
    )
    (ok true)
  )
)

;; Public Functions - Mission Management

;; Create a new relief mission
(define-public (create-mission 
  (title (string-ascii 200))
  (description (string-ascii 500))
  (location (string-ascii 100))
  (duration-blocks uint)
  (mission-type (string-ascii 50))
  (volunteers-needed uint)
  (emergency bool)
  )
  (let
    (
      (caller tx-sender)
      (org-lookup (unwrap! (map-get? organization-by-principal { admin: caller }) err-not-found))
      (org-id (get org-id org-lookup))
      (org (unwrap! (map-get? organizations { org-id: org-id }) err-not-found))
      (new-mission-id (+ (var-get mission-nonce) u1))
      (points (if emergency points-emergency-response points-mission-complete))
    )
    (asserts! (get verified org) err-not-verified)
    (asserts! (get active org) err-unauthorized)
    (asserts! (is-valid-string title) err-invalid-input)
    (asserts! (is-valid-string description) err-invalid-input)
    (asserts! (> duration-blocks u0) err-invalid-input)
    (asserts! (> volunteers-needed u0) err-invalid-input)
    
    (map-set missions
      { mission-id: new-mission-id }
      {
        org-id: org-id,
        title: title,
        description: description,
        location: location,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height duration-blocks),
        mission-type: mission-type,
        points-value: points,
        volunteers-needed: volunteers-needed,
        volunteers-enrolled: u0,
        status: "active",
        emergency: emergency
      }
    )
    
    (map-set organizations
      { org-id: org-id }
      (merge org { total-missions: (+ (get total-missions org) u1) })
    )
    
    (var-set mission-nonce new-mission-id)
    (var-set total-missions (+ (var-get total-missions) u1))
    (ok new-mission-id)
  )
)

;; Close a mission
(define-public (close-mission (mission-id uint))
  (let
    (
      (caller tx-sender)
      (mission (unwrap! (map-get? missions { mission-id: mission-id }) err-not-found))
      (org (unwrap! (map-get? organizations { org-id: (get org-id mission) }) err-not-found))
    )
    (asserts! (is-eq caller (get admin org)) err-unauthorized)
    
    (map-set missions
      { mission-id: mission-id }
      (merge mission { status: "closed" })
    )
    (ok true)
  )
)

;; Public Functions - Certification Management

;; Certify volunteer participation in a mission
(define-public (certify-volunteer-participation
  (mission-id uint)
  (volunteer-id uint)
  (hours-contributed uint)
  (role (string-ascii 50))
  (notes (string-ascii 300))
  )
  (let
    (
      (caller tx-sender)
      (org-lookup (unwrap! (map-get? organization-by-principal { admin: caller }) err-not-found))
      (org-id (get org-id org-lookup))
      (org (unwrap! (map-get? organizations { org-id: org-id }) err-not-found))
      (mission (unwrap! (map-get? missions { mission-id: mission-id }) err-not-found))
      (volunteer (unwrap! (map-get? volunteers { volunteer-id: volunteer-id }) err-not-found))
      (new-cert-id (+ (var-get certification-nonce) u1))
      (base-points (get points-value mission))
      (role-bonus (if (is-eq role "leader") points-leadership-role u0))
      (total-points (+ base-points role-bonus))
      (new-reputation (+ (get reputation-score volunteer) total-points))
      (new-level (calculate-level new-reputation))
      (participation-key { volunteer-id: volunteer-id, mission-id: mission-id })
    )
    (asserts! (get verified org) err-not-verified)
    (asserts! (is-eq (get org-id mission) org-id) err-unauthorized)
    (asserts! (get active volunteer) err-not-found)
    (asserts! (> hours-contributed u0) err-invalid-input)
    (asserts! (is-none (map-get? volunteer-mission-participation participation-key)) err-already-certified)
    
    ;; Create certification record
    (map-set certifications
      { cert-id: new-cert-id }
      {
        mission-id: mission-id,
        volunteer-id: volunteer-id,
        org-id: org-id,
        hours-contributed: hours-contributed,
        points-awarded: total-points,
        certification-block: stacks-block-height,
        role: role,
        verified: true,
        notes: notes
      }
    )
    
    ;; Mark participation as certified
    (map-set volunteer-mission-participation
      participation-key
      { certified: true, cert-id: new-cert-id }
    )
    
    ;; Update volunteer stats
    (map-set volunteers
      { volunteer-id: volunteer-id }
      (merge volunteer {
        reputation-score: new-reputation,
        total-missions: (+ (get total-missions volunteer) u1),
        total-hours: (+ (get total-hours volunteer) hours-contributed),
        level: new-level
      })
    )
    
    ;; Update organization stats
    (map-set organizations
      { org-id: org-id }
      (merge org { total-certifications: (+ (get total-certifications org) u1) })
    )
    
    ;; Update mission enrollment count
    (map-set missions
      { mission-id: mission-id }
      (merge mission { volunteers-enrolled: (+ (get volunteers-enrolled mission) u1) })
    )
    
    ;; Update mission certifications count
    (let
      (
        (current-count (default-to { count: u0 } (map-get? mission-certifications-count { mission-id: mission-id })))
      )
      (map-set mission-certifications-count
        { mission-id: mission-id }
        { count: (+ (get count current-count) u1) }
      )
    )
    
    (var-set certification-nonce new-cert-id)
    (var-set total-certifications (+ (var-get total-certifications) u1))
    (ok new-cert-id)
  )
)

;; Award achievement badge to volunteer
(define-public (award-achievement
  (volunteer-id uint)
  (achievement-type (string-ascii 50))
  (description (string-ascii 200))
  )
  (let
    (
      (caller tx-sender)
      (volunteer (unwrap! (map-get? volunteers { volunteer-id: volunteer-id }) err-not-found))
    )
    (asserts! (is-eq caller contract-owner) err-owner-only)
    (asserts! (is-valid-string achievement-type) err-invalid-input)
    
    (map-set volunteer-achievements
      { volunteer-id: volunteer-id, achievement-type: achievement-type }
      { earned-block: stacks-block-height, description: description }
    )
    (ok true)
  )
)

;; Read-only Functions - Getters

;; Get organization details
(define-read-only (get-organization (org-id uint))
  (ok (map-get? organizations { org-id: org-id }))
)

;; Get organization by principal
(define-read-only (get-organization-by-admin (admin principal))
  (match (map-get? organization-by-principal { admin: admin })
    lookup (ok (map-get? organizations { org-id: (get org-id lookup) }))
    (ok none)
  )
)

;; Get volunteer details
(define-read-only (get-volunteer (volunteer-id uint))
  (ok (map-get? volunteers { volunteer-id: volunteer-id }))
)

;; Get volunteer by principal
(define-read-only (get-volunteer-by-wallet (wallet principal))
  (match (map-get? volunteer-by-principal { wallet: wallet })
    lookup (ok (map-get? volunteers { volunteer-id: (get volunteer-id lookup) }))
    (ok none)
  )
)

;; Get mission details
(define-read-only (get-mission (mission-id uint))
  (ok (map-get? missions { mission-id: mission-id }))
)

;; Get certification details
(define-read-only (get-certification (cert-id uint))
  (ok (map-get? certifications { cert-id: cert-id }))
)

;; Check if volunteer participated in mission
(define-read-only (get-volunteer-mission-status (volunteer-id uint) (mission-id uint))
  (ok (map-get? volunteer-mission-participation { volunteer-id: volunteer-id, mission-id: mission-id }))
)

;; Get volunteer achievement
(define-read-only (get-volunteer-achievement (volunteer-id uint) (achievement-type (string-ascii 50)))
  (ok (map-get? volunteer-achievements { volunteer-id: volunteer-id, achievement-type: achievement-type }))
)

;; Get mission certifications count
(define-read-only (get-mission-certifications-count (mission-id uint))
  (ok (default-to { count: u0 } (map-get? mission-certifications-count { mission-id: mission-id })))
)

;; Get system statistics
(define-read-only (get-system-stats)
  (ok {
    total-organizations: (var-get total-organizations),
    total-volunteers: (var-get total-volunteers),
    total-missions: (var-get total-missions),
    total-certifications: (var-get total-certifications)
  })
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok contract-owner)
)

;; Check if principal is contract owner
(define-read-only (is-contract-owner (caller principal))
  (ok (is-eq caller contract-owner))
)

;; title: helpnet-core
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

