;; Task Board Contract
;; Module for managing tasks, deadlines, and progress tracking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-board-not-found (err u101))
(define-constant err-task-not-found (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-invalid-priority (err u105))
(define-constant err-deadline-passed (err u106))
(define-constant err-invalid-input (err u107))

;; Task status constants
(define-constant status-todo u1)
(define-constant status-in-progress u2)
(define-constant status-review u3)
(define-constant status-completed u4)
(define-constant status-blocked u5)

;; Priority constants
(define-constant priority-low u1)
(define-constant priority-medium u2)
(define-constant priority-high u3)
(define-constant priority-critical u4)

;; Data Variables
(define-data-var next-board-id uint u1)
(define-data-var next-task-id uint u1)
(define-data-var total-boards uint u0)
(define-data-var total-tasks uint u0)

;; Board structure
(define-map boards
  { board-id: uint }
  {
    owner: principal,
    name: (string-ascii 64),
    description: (string-ascii 256),
    created-at: uint,
    team-members: (list 10 principal),
    is-active: bool,
    task-count: uint
  }
)

;; Task structure
(define-map tasks
  { task-id: uint }
  {
    board-id: uint,
    title: (string-ascii 128),
    description: (string-ascii 512),
    assignee: (optional principal),
    creator: principal,
    status: uint,
    priority: uint,
    created-at: uint,
    updated-at: uint,
    deadline: (optional uint),
    estimated-hours: (optional uint),
    actual-hours: uint,
    tags: (list 5 (string-ascii 32)),
    dependencies: (list 5 uint)
  }
)

;; Board members mapping
(define-map board-members
  { board-id: uint, member: principal }
  { role: (string-ascii 32), added-at: uint, permissions: uint }
)

;; Task comments
(define-map task-comments
  { task-id: uint, comment-id: uint }
  {
    author: principal,
    content: (string-ascii 512),
    created-at: uint
  }
)

;; Task activity log
(define-map task-activities
  { task-id: uint, activity-id: uint }
  {
    action: (string-ascii 64),
    actor: principal,
    old-value: (optional (string-ascii 128)),
    new-value: (optional (string-ascii 128)),
    timestamp: uint
  }
)

;; User task assignments
(define-map user-assignments
  { user: principal, assignment-id: uint }
  {
    task-id: uint,
    board-id: uint,
    assigned-at: uint,
    is-active: bool
  }
)

;; Board statistics
(define-map board-stats
  { board-id: uint }
  {
    total-tasks: uint,
    completed-tasks: uint,
    in-progress-tasks: uint,
    overdue-tasks: uint,
    total-time-logged: uint
  }
)

;; Private Functions

;; Check if user is board member or owner
(define-private (is-board-member (board-id uint) (user principal))
  (let ((board-option (map-get? boards { board-id: board-id })))
    (match board-option
      board-data (or 
        (is-eq (get owner board-data) user)
        (is-some (index-of (get team-members board-data) user))
      )
      false
    )
  )
)

;; Validate task status
(define-private (is-valid-status (status uint))
  (and (>= status u1) (<= status u5))
)

;; Validate priority
(define-private (is-valid-priority (priority uint))
  (and (>= priority u1) (<= priority u4))
)

;; Update board statistics
(define-private (update-board-stats (board-id uint))
  (let ((current-stats (default-to 
                        { total-tasks: u0, completed-tasks: u0, in-progress-tasks: u0, overdue-tasks: u0, total-time-logged: u0 }
                        (map-get? board-stats { board-id: board-id })))
        (board-tasks (filter-board-tasks board-id)))
    ;; Note: This is a simplified version - in practice you'd need to iterate through tasks
    (map-set board-stats
      { board-id: board-id }
      (merge current-stats {
        total-tasks: (+ (get total-tasks current-stats) u1)
      })
    )
  )
)

;; Get tasks for a specific board (simplified)
(define-private (filter-board-tasks (board-id uint))
  ;; This is a placeholder - actual implementation would filter tasks by board-id
  (list)
)

;; Log task activity
(define-private (log-task-activity (task-id uint) (action (string-ascii 64)) (old-value (optional (string-ascii 128))) (new-value (optional (string-ascii 128))))
  (let ((activity-id stacks-block-height)) ;; Using block height as activity ID
    (map-set task-activities
      { task-id: task-id, activity-id: activity-id }
      {
        action: action,
        actor: tx-sender,
        old-value: old-value,
        new-value: new-value,
        timestamp: stacks-block-height
      }
    )
  )
)

;; Public Functions

;; Create a new board
(define-public (create-board (name (string-ascii 64)) (description (string-ascii 256)))
  (let ((board-id (var-get next-board-id))
        (caller tx-sender))
    (asserts! (> (len name) u0) err-invalid-input)
    
    (map-set boards
      { board-id: board-id }
      {
        owner: caller,
        name: name,
        description: description,
        created-at: stacks-block-height,
        team-members: (list caller),
        is-active: true,
        task-count: u0
      }
    )
    
    ;; Add creator as board member
    (map-set board-members
      { board-id: board-id, member: caller }
      { role: "owner", added-at: stacks-block-height, permissions: u255 }
    )
    
    ;; Initialize board statistics
    (map-set board-stats
      { board-id: board-id }
      { total-tasks: u0, completed-tasks: u0, in-progress-tasks: u0, overdue-tasks: u0, total-time-logged: u0 }
    )
    
    (var-set next-board-id (+ board-id u1))
    (var-set total-boards (+ (var-get total-boards) u1))
    
    (ok board-id)
  )
)

;; Add team member to board
(define-public (add-team-member (board-id uint) (member principal) (role (string-ascii 32)))
  (let ((board-option (map-get? boards { board-id: board-id })))
    (asserts! (is-some board-option) err-board-not-found)
    (let ((board-data (unwrap! board-option err-board-not-found)))
      (asserts! (is-eq (get owner board-data) tx-sender) err-unauthorized)
      
      ;; Add member to team
      (let ((current-members (get team-members board-data)))
        (asserts! (< (len current-members) u10) err-invalid-input) ;; Max 10 members
        
        (map-set boards
          { board-id: board-id }
          (merge board-data {
            team-members: (unwrap! (as-max-len? (append current-members member) u10) err-invalid-input)
          })
        )
        
        (map-set board-members
          { board-id: board-id, member: member }
          { role: role, added-at: stacks-block-height, permissions: u31 }
        )
        
        (ok true)
      )
    )
  )
)

;; Create a new task
(define-public (create-task (board-id uint) (title (string-ascii 128)) (description (string-ascii 512)) (priority uint) (deadline (optional uint)))
  (let ((task-id (var-get next-task-id))
        (caller tx-sender))
    (asserts! (is-board-member board-id caller) err-unauthorized)
    (asserts! (> (len title) u0) err-invalid-input)
    (asserts! (is-valid-priority priority) err-invalid-priority)
    
    ;; Check if deadline is in the future (if provided)
    (match deadline
      some-deadline (asserts! (> some-deadline stacks-block-height) err-deadline-passed)
      true
    )
    
    (map-set tasks
      { task-id: task-id }
      {
        board-id: board-id,
        title: title,
        description: description,
        assignee: none,
        creator: caller,
        status: status-todo,
        priority: priority,
        created-at: stacks-block-height,
        updated-at: stacks-block-height,
        deadline: deadline,
        estimated-hours: none,
        actual-hours: u0,
        tags: (list),
        dependencies: (list)
      }
    )
    
    ;; Update board task count
    (let ((board-data (unwrap! (map-get? boards { board-id: board-id }) err-board-not-found)))
      (map-set boards
        { board-id: board-id }
        (merge board-data {
          task-count: (+ (get task-count board-data) u1)
        })
      )
    )
    
    ;; Log activity
    (log-task-activity task-id "created" none (some title))
    
    ;; Update board statistics
    (update-board-stats board-id)
    
    (var-set next-task-id (+ task-id u1))
    (var-set total-tasks (+ (var-get total-tasks) u1))
    
    (ok task-id)
  )
)

;; Assign task to team member
(define-public (assign-task (task-id uint) (assignee principal))
  (let ((task-option (map-get? tasks { task-id: task-id })))
    (asserts! (is-some task-option) err-task-not-found)
    (let ((task-data (unwrap! task-option err-task-not-found)))
      (asserts! (is-board-member (get board-id task-data) tx-sender) err-unauthorized)
      (asserts! (is-board-member (get board-id task-data) assignee) err-unauthorized)
      
      (let ((old-assignee (match (get assignee task-data)
                            some-assignee (some "assigned")
                            none)))
        
        (map-set tasks
          { task-id: task-id }
          (merge task-data {
            assignee: (some assignee),
            updated-at: stacks-block-height
          })
        )
        
        ;; Add to user assignments
        (map-set user-assignments
          { user: assignee, assignment-id: stacks-block-height }
          {
            task-id: task-id,
            board-id: (get board-id task-data),
            assigned-at: stacks-block-height,
            is-active: true
          }
        )
        
        ;; Log activity
        (log-task-activity task-id "assigned" old-assignee (some "assigned"))
        
        (ok true)
      )
    )
  )
)

;; Update task status
(define-public (update-task-status (task-id uint) (new-status uint))
  (let ((task-option (map-get? tasks { task-id: task-id })))
    (asserts! (is-some task-option) err-task-not-found)
    (asserts! (is-valid-status new-status) err-invalid-status)
    
    (let ((task-data (unwrap! task-option err-task-not-found)))
      (asserts! (is-board-member (get board-id task-data) tx-sender) err-unauthorized)
      
      (let ((old-status (get status task-data)))
        (map-set tasks
          { task-id: task-id }
          (merge task-data {
            status: new-status,
            updated-at: stacks-block-height
          })
        )
        
        ;; Log activity
        (log-task-activity task-id "status-changed" (some "status") (some "status"))
        
        (ok true)
      )
    )
  )
)

;; Log time worked on task
(define-public (log-work-time (task-id uint) (hours uint))
  (let ((task-option (map-get? tasks { task-id: task-id })))
    (asserts! (is-some task-option) err-task-not-found)
    
    (let ((task-data (unwrap! task-option err-task-not-found)))
      (asserts! (is-board-member (get board-id task-data) tx-sender) err-unauthorized)
      
      (map-set tasks
        { task-id: task-id }
        (merge task-data {
          actual-hours: (+ (get actual-hours task-data) hours),
          updated-at: stacks-block-height
        })
      )
      
      ;; Log activity
      (log-task-activity task-id "time-logged" none (some "hours"))
      
      (ok true)
    )
  )
)

;; Add comment to task
(define-public (add-task-comment (task-id uint) (content (string-ascii 512)))
  (let ((task-option (map-get? tasks { task-id: task-id })))
    (asserts! (is-some task-option) err-task-not-found)
    (asserts! (> (len content) u0) err-invalid-input)
    
    (let ((task-data (unwrap! task-option err-task-not-found))
          (comment-id stacks-block-height))
      (asserts! (is-board-member (get board-id task-data) tx-sender) err-unauthorized)
      
      (map-set task-comments
        { task-id: task-id, comment-id: comment-id }
        {
          author: tx-sender,
          content: content,
          created-at: stacks-block-height
        }
      )
      
      ;; Log activity
      (log-task-activity task-id "comment-added" none (some "comment"))
      
      (ok comment-id)
    )
  )
)

;; Read-only Functions

;; Get board information
(define-read-only (get-board (board-id uint))
  (map-get? boards { board-id: board-id })
)

;; Get task information
(define-read-only (get-task (task-id uint))
  (map-get? tasks { task-id: task-id })
)

;; Get board statistics
(define-read-only (get-board-statistics (board-id uint))
  (map-get? board-stats { board-id: board-id })
)

;; Get task comments
(define-read-only (get-task-comment (task-id uint) (comment-id uint))
  (map-get? task-comments { task-id: task-id, comment-id: comment-id })
)

;; Get task activity
(define-read-only (get-task-activity (task-id uint) (activity-id uint))
  (map-get? task-activities { task-id: task-id, activity-id: activity-id })
)

;; Get board member information
(define-read-only (get-board-member (board-id uint) (member principal))
  (map-get? board-members { board-id: board-id, member: member })
)

;; Get user assignment
(define-read-only (get-user-assignment (user principal) (assignment-id uint))
  (map-get? user-assignments { user: user, assignment-id: assignment-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
  (ok {
    total-boards: (var-get total-boards),
    total-tasks: (var-get total-tasks)
  })
)

;; Check if user is board member
(define-read-only (check-board-membership (board-id uint) (user principal))
  (ok (is-board-member board-id user))
)
