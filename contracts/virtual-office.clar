;; Virtual Office Contract
;; Module to create interactive virtual spaces for team collaboration

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-office-not-found (err u201))
(define-constant err-room-not-found (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-room-occupied (err u204))
(define-constant err-invalid-capacity (err u205))
(define-constant err-booking-conflict (err u206))
(define-constant err-invalid-input (err u207))
(define-constant err-permission-denied (err u208))

;; Room type constants
(define-constant room-meeting u1)
(define-constant room-focus u2)
(define-constant room-collaboration u3)
(define-constant room-social u4)
(define-constant room-presentation u5)

;; Presence status constants
(define-constant status-available u1)
(define-constant status-busy u2)
(define-constant status-in-meeting u3)
(define-constant status-away u4)
(define-constant status-offline u5)

;; Access level constants
(define-constant access-public u1)
(define-constant access-team u2)
(define-constant access-private u3)
(define-constant access-admin u4)

;; Data Variables
(define-data-var next-office-id uint u1)
(define-data-var next-room-id uint u1)
(define-data-var next-booking-id uint u1)
(define-data-var total-offices uint u0)
(define-data-var total-rooms uint u0)

;; Office structure
(define-map offices
  { office-id: uint }
  {
    owner: principal,
    name: (string-ascii 64),
    description: (string-ascii 256),
    created-at: uint,
    team-members: (list 20 principal),
    is-active: bool,
    max-rooms: uint,
    current-rooms: uint,
    office-settings: {
      timezone: (string-ascii 32),
      work-hours-start: uint,
      work-hours-end: uint,
      allow-guest-access: bool
    }
  }
)

;; Room structure
(define-map rooms
  { room-id: uint }
  {
    office-id: uint,
    name: (string-ascii 64),
    room-type: uint,
    capacity: uint,
    current-occupancy: uint,
    created-at: uint,
    creator: principal,
    access-level: uint,
    is-bookable: bool,
    equipment: (list 10 (string-ascii 32)),
    room-settings: {
      enable-recording: bool,
      enable-screen-share: bool,
      enable-whiteboard: bool,
      background-music: bool
    }
  }
)

;; User presence tracking
(define-map user-presence
  { user: principal, office-id: uint }
  {
    status: uint,
    current-room: (optional uint),
    last-seen: uint,
    status-message: (string-ascii 128),
    calendar-busy: bool,
    available-until: (optional uint)
  }
)

;; Room bookings
(define-map room-bookings
  { booking-id: uint }
  {
    room-id: uint,
    office-id: uint,
    organizer: principal,
    title: (string-ascii 128),
    start-time: uint,
    end-time: uint,
    attendees: (list 15 principal),
    created-at: uint,
    is-recurring: bool,
    booking-status: uint ;; 1=active, 2=cancelled, 3=completed
  }
)

;; Office member permissions
(define-map office-permissions
  { office-id: uint, member: principal }
  {
    role: (string-ascii 32),
    permissions: uint, ;; Bitfield for different permissions
    added-at: uint,
    added-by: principal
  }
)

;; Room activity logs
(define-map room-activities
  { room-id: uint, activity-id: uint }
  {
    action: (string-ascii 64),
    user: principal,
    timestamp: uint,
    details: (optional (string-ascii 256))
  }
)

;; Office analytics
(define-map office-analytics
  { office-id: uint, date: uint }
  {
    total-meetings: uint,
    total-meeting-hours: uint,
    active-users: uint,
    peak-occupancy: uint,
    room-utilization: uint
  }
)

;; Virtual resources (equipment, tools)
(define-map virtual-resources
  { resource-id: uint }
  {
    office-id: uint,
    name: (string-ascii 64),
    resource-type: (string-ascii 32),
    is-available: bool,
    current-user: (optional principal),
    booking-required: bool
  }
)

;; Private Functions

;; Check if user is office member
(define-private (is-office-member (office-id uint) (user principal))
  (let ((office-option (map-get? offices { office-id: office-id })))
    (match office-option
      office-data (or 
        (is-eq (get owner office-data) user)
        (is-some (index-of (get team-members office-data) user))
      )
      false
    )
  )
)

;; Check room access permissions
(define-private (can-access-room (room-id uint) (user principal))
  (let ((room-option (map-get? rooms { room-id: room-id })))
    (match room-option
      room-data (let ((office-id (get office-id room-data))
                      (access-level (get access-level room-data)))
        (if (is-eq access-level access-public)
            true
            (is-office-member office-id user)
        )
      )
      false
    )
  )
)

;; Check for booking conflicts
(define-private (has-booking-conflict (room-id uint) (start-time uint) (end-time uint))
  ;; Simplified conflict check - in practice would iterate through existing bookings
  false
)

;; Log room activity
(define-private (log-room-activity (room-id uint) (action (string-ascii 64)) (details (optional (string-ascii 256))))
  (let ((activity-id stacks-block-height))
    (map-set room-activities
      { room-id: room-id, activity-id: activity-id }
      {
        action: action,
        user: tx-sender,
        timestamp: stacks-block-height,
        details: details
      }
    )
  )
)

;; Update office analytics
(define-private (update-office-analytics (office-id uint))
  (let ((today (/ stacks-block-height u144))) ;; Approximate day
    (let ((current-analytics (default-to 
                             { total-meetings: u0, total-meeting-hours: u0, active-users: u0, peak-occupancy: u0, room-utilization: u0 }
                             (map-get? office-analytics { office-id: office-id, date: today }))))
      (map-set office-analytics
        { office-id: office-id, date: today }
        (merge current-analytics {
          active-users: (+ (get active-users current-analytics) u1)
        })
      )
    )
  )
)

;; Public Functions

;; Create a new virtual office
(define-public (create-office (name (string-ascii 64)) (description (string-ascii 256)) (timezone (string-ascii 32)))
  (let ((office-id (var-get next-office-id))
        (caller tx-sender))
    (asserts! (> (len name) u0) err-invalid-input)
    
    (map-set offices
      { office-id: office-id }
      {
        owner: caller,
        name: name,
        description: description,
        created-at: stacks-block-height,
        team-members: (list caller),
        is-active: true,
        max-rooms: u50,
        current-rooms: u0,
        office-settings: {
          timezone: timezone,
          work-hours-start: u9, ;; 9 AM
          work-hours-end: u17,  ;; 5 PM
          allow-guest-access: false
        }
      }
    )
    
    ;; Set creator permissions
    (map-set office-permissions
      { office-id: office-id, member: caller }
      { role: "owner", permissions: u255, added-at: stacks-block-height, added-by: caller }
    )
    
    ;; Initialize user presence
    (map-set user-presence
      { user: caller, office-id: office-id }
      {
        status: status-available,
        current-room: none,
        last-seen: stacks-block-height,
        status-message: "Available",
        calendar-busy: false,
        available-until: none
      }
    )
    
    (var-set next-office-id (+ office-id u1))
    (var-set total-offices (+ (var-get total-offices) u1))
    
    (ok office-id)
  )
)

;; Add team member to office
(define-public (add-office-member (office-id uint) (member principal) (role (string-ascii 32)))
  (let ((office-option (map-get? offices { office-id: office-id })))
    (asserts! (is-some office-option) err-office-not-found)
    (let ((office-data (unwrap! office-option err-office-not-found)))
      (asserts! (is-eq (get owner office-data) tx-sender) err-unauthorized)
      
      (let ((current-members (get team-members office-data)))
        (asserts! (< (len current-members) u20) err-invalid-input)
        
        (map-set offices
          { office-id: office-id }
          (merge office-data {
            team-members: (unwrap! (as-max-len? (append current-members member) u20) err-invalid-input)
          })
        )
        
        (map-set office-permissions
          { office-id: office-id, member: member }
          { role: role, permissions: u31, added-at: stacks-block-height, added-by: tx-sender }
        )
        
        ;; Initialize member presence
        (map-set user-presence
          { user: member, office-id: office-id }
          {
            status: status-offline,
            current-room: none,
            last-seen: stacks-block-height,
            status-message: "Just joined",
            calendar-busy: false,
            available-until: none
          }
        )
        
        (ok true)
      )
    )
  )
)

;; Create a new room in the office
(define-public (create-room (office-id uint) (name (string-ascii 64)) (room-type uint) (capacity uint) (access-level uint))
  (let ((room-id (var-get next-room-id))
        (caller tx-sender))
    (asserts! (is-office-member office-id caller) err-unauthorized)
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (and (>= room-type u1) (<= room-type u5)) err-invalid-input)
    (asserts! (and (> capacity u0) (<= capacity u50)) err-invalid-capacity)
    (asserts! (and (>= access-level u1) (<= access-level u4)) err-invalid-input)
    
    ;; Check office room limit
    (let ((office-data (unwrap! (map-get? offices { office-id: office-id }) err-office-not-found)))
      (asserts! (< (get current-rooms office-data) (get max-rooms office-data)) err-invalid-input)
      
      (map-set rooms
        { room-id: room-id }
        {
          office-id: office-id,
          name: name,
          room-type: room-type,
          capacity: capacity,
          current-occupancy: u0,
          created-at: stacks-block-height,
          creator: caller,
          access-level: access-level,
          is-bookable: true,
          equipment: (list),
          room-settings: {
            enable-recording: false,
            enable-screen-share: true,
            enable-whiteboard: true,
            background-music: false
          }
        }
      )
      
      ;; Update office room count
      (map-set offices
        { office-id: office-id }
        (merge office-data {
          current-rooms: (+ (get current-rooms office-data) u1)
        })
      )
      
      ;; Log activity
      (log-room-activity room-id "created" (some name))
      
      (var-set next-room-id (+ room-id u1))
      (var-set total-rooms (+ (var-get total-rooms) u1))
      
      (ok room-id)
    )
  )
)

;; Join a room
(define-public (join-room (room-id uint))
  (let ((room-option (map-get? rooms { room-id: room-id }))
        (caller tx-sender))
    (asserts! (is-some room-option) err-room-not-found)
    (let ((room-data (unwrap! room-option err-room-not-found)))
      (asserts! (can-access-room room-id caller) err-unauthorized)
      (asserts! (< (get current-occupancy room-data) (get capacity room-data)) err-room-occupied)
      
      ;; Update room occupancy
      (map-set rooms
        { room-id: room-id }
        (merge room-data {
          current-occupancy: (+ (get current-occupancy room-data) u1)
        })
      )
      
      ;; Update user presence
      (let ((office-id (get office-id room-data)))
        (let ((presence-data (default-to 
                             { status: status-available, current-room: none, last-seen: u0, status-message: "", calendar-busy: false, available-until: none }
                             (map-get? user-presence { user: caller, office-id: office-id }))))
          (map-set user-presence
            { user: caller, office-id: office-id }
            (merge presence-data {
              status: status-busy,
              current-room: (some room-id),
              last-seen: stacks-block-height
            })
          )
        )
      )
      
      ;; Log activity
      (log-room-activity room-id "joined" none)
      
      ;; Update analytics
      (update-office-analytics (get office-id room-data))
      
      (ok true)
    )
  )
)

;; Leave a room
(define-public (leave-room (room-id uint))
  (let ((room-option (map-get? rooms { room-id: room-id }))
        (caller tx-sender))
    (asserts! (is-some room-option) err-room-not-found)
    (let ((room-data (unwrap! room-option err-room-not-found)))
      (asserts! (> (get current-occupancy room-data) u0) err-invalid-input)
      
      ;; Update room occupancy
      (map-set rooms
        { room-id: room-id }
        (merge room-data {
          current-occupancy: (- (get current-occupancy room-data) u1)
        })
      )
      
      ;; Update user presence
      (let ((office-id (get office-id room-data)))
        (let ((presence-option (map-get? user-presence { user: caller, office-id: office-id })))
          (match presence-option
            presence-data (map-set user-presence
              { user: caller, office-id: office-id }
              (merge presence-data {
                status: status-available,
                current-room: none,
                last-seen: stacks-block-height
              })
            )
            true ;; User presence not found, continue
          )
        )
      )
      
      ;; Log activity
      (log-room-activity room-id "left" none)
      
      (ok true)
    )
  )
)

;; Book a room
(define-public (book-room (room-id uint) (title (string-ascii 128)) (start-time uint) (end-time uint) (attendees (list 15 principal)))
  (let ((booking-id (var-get next-booking-id))
        (caller tx-sender))
    (asserts! (can-access-room room-id caller) err-unauthorized)
    (asserts! (> (len title) u0) err-invalid-input)
    (asserts! (> end-time start-time) err-invalid-input)
    (asserts! (> start-time stacks-block-height) err-invalid-input)
    (asserts! (not (has-booking-conflict room-id start-time end-time)) err-booking-conflict)
    
    (let ((room-data (unwrap! (map-get? rooms { room-id: room-id }) err-room-not-found)))
      (asserts! (get is-bookable room-data) err-permission-denied)
      
      (map-set room-bookings
        { booking-id: booking-id }
        {
          room-id: room-id,
          office-id: (get office-id room-data),
          organizer: caller,
          title: title,
          start-time: start-time,
          end-time: end-time,
          attendees: attendees,
          created-at: stacks-block-height,
          is-recurring: false,
          booking-status: u1 ;; active
        }
      )
      
      ;; Log activity
      (log-room-activity room-id "booked" (some title))
      
      (var-set next-booking-id (+ booking-id u1))
      
      (ok booking-id)
    )
  )
)

;; Update user presence status
(define-public (update-presence-status (office-id uint) (new-status uint) (status-message (string-ascii 128)))
  (let ((caller tx-sender))
    (asserts! (is-office-member office-id caller) err-unauthorized)
    (asserts! (and (>= new-status u1) (<= new-status u5)) err-invalid-input)
    
    (let ((presence-data (default-to 
                         { status: status-offline, current-room: none, last-seen: u0, status-message: "", calendar-busy: false, available-until: none }
                         (map-get? user-presence { user: caller, office-id: office-id }))))
      (map-set user-presence
        { user: caller, office-id: office-id }
        (merge presence-data {
          status: new-status,
          last-seen: stacks-block-height,
          status-message: status-message
        })
      )
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get office information
(define-read-only (get-office (office-id uint))
  (map-get? offices { office-id: office-id })
)

;; Get room information
(define-read-only (get-room (room-id uint))
  (map-get? rooms { room-id: room-id })
)

;; Get user presence
(define-read-only (get-user-presence (user principal) (office-id uint))
  (map-get? user-presence { user: user, office-id: office-id })
)

;; Get room booking
(define-read-only (get-room-booking (booking-id uint))
  (map-get? room-bookings { booking-id: booking-id })
)

;; Get office member permissions
(define-read-only (get-office-permissions (office-id uint) (member principal))
  (map-get? office-permissions { office-id: office-id, member: member })
)

;; Get room activity
(define-read-only (get-room-activity (room-id uint) (activity-id uint))
  (map-get? room-activities { room-id: room-id, activity-id: activity-id })
)

;; Get office analytics
(define-read-only (get-office-analytics (office-id uint) (date uint))
  (map-get? office-analytics { office-id: office-id, date: date })
)

;; Get virtual resource
(define-read-only (get-virtual-resource (resource-id uint))
  (map-get? virtual-resources { resource-id: resource-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
  (ok {
    total-offices: (var-get total-offices),
    total-rooms: (var-get total-rooms)
  })
)

;; Check office membership
(define-read-only (check-office-membership (office-id uint) (user principal))
  (ok (is-office-member office-id user))
)

;; Check room access
(define-read-only (check-room-access (room-id uint) (user principal))
  (ok (can-access-room room-id user))
)
