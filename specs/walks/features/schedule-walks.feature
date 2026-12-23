Feature: Scheduling walks
  As a dog walker
  I want to book walks for my clients' dogs
  So that my day is planned and every walk is guaranteed to reach my records

  These scenarios are acceptance criteria, not suggestions. An
  implementation that fails any of them is wrong. If a scenario is
  itself wrong, that is a versioned change to this file.

  Every operation needs the walker's session token in the bearer_auth
  header, and a walker only ever sees their own walks.

  Background:
    Given the walker "walker-anna" is signed in
    And the walker has a dog "Biscuit"
    And the walker has a dog "Rex"

  Scenario: A walk is scheduled and its event is guaranteed
    When the walker schedules a 45 minute walk for "Biscuit" and "Rex" via scheduleWalk
    Then the response status is 201
    And the walk status is "scheduled"
    And the walk carries a walk_id, the scheduled_at, duration_minutes 45, both dog_ids, the notes and created_at
    And a "WalkScheduled" event is guaranteed to be published for the walk

  Scenario: The walk and its event succeed or fail together
    Given event publication is unavailable
    When the walker schedules a 30 minute walk for "Biscuit" via scheduleWalk
    Then the response status is 201
    And the "WalkScheduled" event is published once publication recovers
    And no walk ever exists without its "WalkScheduled" event

  Scenario: Walk events are CloudEvents envelopes
    When the walker schedules a 45 minute walk for "Biscuit" and "Rex" via scheduleWalk
    Then a "WalkScheduled" event is published on "walks.scheduled.v1"
    And the envelope carries specversion "1.0", a unique id and a time
    And the envelope source is /walks and its type is com.hungovercoders.walks.scheduled.v1
    And the envelope subject is the walk_id, with datacontenttype "application/json"
    And the data carries the walk_id, walker_id, scheduled_at, duration_minutes and dog_ids
    And handlers dedupe on the envelope id, not the natural key

  Scenario: A walk can be fetched by its id
    Given the walker scheduled a walk for "Biscuit"
    When the walk is fetched by walk_id via getWalk
    Then the response status is 200
    And the walk carries the walk_id, scheduled_at, duration_minutes, dog_ids, status, notes and created_at

  Scenario: Fetching an unknown walk returns 404
    When an unknown walk_id is fetched via getWalk
    Then the response status is 404
    And the problem body carries an error_code and message

  Scenario: Walks are listed soonest first
    Given the walker scheduled a walk for "Biscuit" at "2026-11-02T09:00:00Z"
    And the walker scheduled a walk for "Rex" at "2026-11-01T09:00:00Z"
    When the walks are listed via listWalks
    Then the response status is 200
    And the walks list carries the "Rex" walk before the "Biscuit" walk

  Scenario: Walks are listed for a window of scheduled times
    Given the walker scheduled a walk for "Biscuit" at "2026-11-02T09:00:00Z"
    And the walker scheduled a walk for "Rex" at "2026-11-09T09:00:00Z"
    When the walks are listed via listWalks with scheduled_from "2026-11-02T00:00:00Z" and scheduled_to "2026-11-03T00:00:00Z"
    Then the response status is 200
    And the walks list carries the "Biscuit" walk but not the "Rex" walk

  Scenario: Walks are listed by status
    Given the walker scheduled a walk for "Biscuit"
    And the walker scheduled a walk for "Rex" and cancelled it because "client_request"
    When the walks are listed via listWalks with status "cancelled"
    Then the response status is 200
    And the walks list carries the "Rex" walk but not the "Biscuit" walk

  Scenario Outline: Walks are only listed for well-formed filters
    When the walks are listed via listWalks with <filter>
    Then the response status is 400
    And the problem body carries an error_code and message

    Examples:
      | filter                                   |
      | a scheduled_from that is not a date-time |
      | a scheduled_to that is not a date-time   |
      | a status outside the declared statuses   |
      | a dog_id that is not a uuid              |
      | a client_id that is not a uuid           |
      | an order outside the declared orders     |
      | a limit of 0                             |
      | a limit of 101                           |
      | a cursor this API did not issue          |

  Scenario: Walks are listed for one dog
    Given the walker scheduled a walk for "Biscuit"
    And the walker scheduled a walk for "Rex"
    When the walks are listed via listWalks with the dog_id of "Biscuit"
    Then the response status is 200
    And the walks list carries the "Biscuit" walk but not the "Rex" walk

  Scenario: Walks are listed for one client
    Given the walker scheduled a walk for "Biscuit"
    And the walker scheduled a walk for "Mango", another client's dog
    When the walks are listed via listWalks with the client_id of the owner of "Biscuit"
    Then the response status is 200
    And the walks list carries the "Biscuit" walk but not the "Mango" walk

  Scenario: A client's history keeps the walks of a dog since removed
    Given the walker scheduled a walk for "Biscuit" and cancelled it because "client_request"
    And the dog "Biscuit" was removed via deleteDog
    When the walks are listed via listWalks with the client_id of the owner of "Biscuit"
    Then the response status is 200
    And the walks list carries the "Biscuit" walk

  Scenario: Another walker's dog has no walks to list
    Given the walker "walker-omar" scheduled a walk for their dog "Mango"
    When the walker "walker-anna" lists walks with the dog_id of "Mango" via listWalks
    Then the response status is 200
    And the walks list is empty

  Scenario: Walks are listed latest first
    Given the walker scheduled a walk for "Biscuit" at "2026-11-02T09:00:00Z"
    And the walker scheduled a walk for "Rex" at "2026-11-01T09:00:00Z"
    When the walks are listed via listWalks with order "latest_first"
    Then the response status is 200
    And the walks list carries the "Biscuit" walk before the "Rex" walk

  Scenario Outline: Walks are listed a page at a time
    Given the walker scheduled 5 walks for "Biscuit", two of them at the same time
    When the walks are listed a page at a time via listWalks with limit 2 and order "<order>"
    Then there are 3 pages, and only the last carries no next_cursor
    And the pages together are the same walks, in the same order, as listing them without a limit

    Examples:
      | order         |
      | soonest_first |
      | latest_first  |

  Scenario: A scheduled walk is rescheduled in place
    Given the walker scheduled a walk for "Biscuit"
    When the walk's scheduled_at and duration_minutes are changed via updateWalk
    Then the response status is 200
    And the walk's scheduled_at and duration_minutes are the new values
    And the walk's dog_ids and notes are unchanged
    And the walk status is still "scheduled"

  Scenario: A reschedule and its event are guaranteed together
    Given the walker scheduled a walk for "Biscuit"
    When the walk's scheduled_at and duration_minutes are changed via updateWalk
    Then the response status is 200
    And a "WalkRescheduled" event is guaranteed to be published for the walk

  Scenario: The reschedule and its event succeed or fail together
    Given the walker scheduled a walk for "Biscuit"
    And event publication is unavailable
    When the walk's scheduled_at and duration_minutes are changed via updateWalk
    Then the response status is 200
    And the "WalkRescheduled" event is published once publication recovers

  Scenario: A reschedule is a CloudEvents envelope too
    Given the walker scheduled a walk for "Biscuit"
    When the walk's scheduled_at and duration_minutes are changed via updateWalk
    Then a "WalkRescheduled" event is published on "walks.rescheduled.v1"
    And the envelope carries specversion "1.0", a unique id and a time
    And the envelope source is /walks and its type is com.hungovercoders.walks.rescheduled.v1
    And the envelope subject is the walk_id, with datacontenttype "application/json"
    And the data carries the walk_id, walker_id, previous_scheduled_at, scheduled_at, duration_minutes and dog_ids
    And the data's previous_scheduled_at is the old time and its scheduled_at and duration_minutes are the new values
    And handlers dedupe on the envelope id, not the natural key

  Scenario Outline: Each change to when, how long or which dogs is an event
    Given the walker scheduled a walk for "Biscuit"
    When the walk's <field> is changed to a new value via updateWalk
    Then the response status is 200
    And 1 "WalkRescheduled" event is committed for the walk

    Examples:
      | field            |
      | scheduled_at     |
      | duration_minutes |
      | dog_ids          |

  Scenario Outline: An update that does not move the booking publishes nothing
    Given the walker scheduled a walk for "Biscuit"
    When the walk is updated with <update> via updateWalk
    Then the response status is 200
    And 0 "WalkRescheduled" events are committed for the walk

    Examples:
      | update                                                       |
      | new notes only                                               |
      | the scheduled_at, duration_minutes and dog_ids it already has |

  Scenario: Every reschedule lands in the walk history
    Given the walker scheduled a walk for "Biscuit"
    When the walk is rescheduled twice via updateWalk
    Then the history table walk_rescheduled_events carries 2 rows for the walk, each with its event_id, event_type, event_source, event_time, walk_id, walker_id, previous_scheduled_at, scheduled_at, duration_minutes and dog_ids
    And the history table walk_scheduled_events still carries the time the walk was first booked for

  Scenario: Empty notes are the same as none
    When the walker schedules a walk for "Biscuit" with empty notes via scheduleWalk
    Then the response status is 201
    And the walk carries no notes

  Scenario: A scheduled walk is not moved to an archived dog
    Given the walker scheduled a walk for "Biscuit"
    And the dog "Rex" was archived via archiveDog
    When the walk's dog_ids are changed to "Rex" via updateWalk
    Then the response status is 400
    And the problem body carries an error_code and message

  Scenario: Walks of an archived dog are still listed
    Given the walker scheduled a walk for "Biscuit" and cancelled it because "client_request"
    And the dog "Biscuit" was archived via archiveDog
    When the walks are listed via listWalks with the dog_id of "Biscuit"
    Then the response status is 200
    And the walks list carries the "Biscuit" walk

  Scenario: A scheduled walk's notes can be cleared
    Given the walker scheduled a walk for "Biscuit"
    When the walk's notes are cleared with an empty string via updateWalk
    Then the response status is 200
    And the walk carries no notes

  Scenario: A walk that has started cannot be amended
    Given the walker scheduled a walk for "Biscuit" and started it
    When the walk's duration_minutes is changed via updateWalk
    Then the response status is 409
    And the problem body carries an error_code and message

  Scenario: Another walker's walk is not visible
    Given the walker "walker-omar" scheduled a walk for their dog "Mango"
    When the walker "walker-anna" fetches that walk_id via getWalk
    Then the response status is 404
    And the walker "walker-anna" does not see the "Mango" walk via listWalks

  Scenario: A request without a session token is rejected
    When the walks are listed via listWalks without a bearer_auth token
    Then the response status is 401
    And the problem body carries an error_code and message

  Scenario Outline: A walk needs at least one of the walker's dogs and a positive duration
    When the walker schedules a walk with <problem> via scheduleWalk
    Then the response status is 400
    And the problem body carries an error_code and message

    Examples:
      | problem                                     |
      | no dog_ids                                  |
      | a dog_id that is not one of the walker's dogs |
      | a dog_id of an archived dog                 |
      | a duration_minutes of 0                     |
      | a duration_minutes of 1441                  |
      | 21 dog_ids                                  |
      | notes of 4001 characters                    |

  Scenario: A walk at the limits is accepted
    When the walker schedules a 1440 minute walk for "Biscuit" with notes of 4000 characters via scheduleWalk
    Then the response status is 201
    And the walk carries those notes and duration_minutes 1440
