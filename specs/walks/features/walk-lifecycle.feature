Feature: Walking, completing and cancelling walks
  As a dog walker
  I want to mark each walk started, completed or cancelled
  So that clients and my records reflect what actually happened

  These scenarios are acceptance criteria, not suggestions. An
  implementation that fails any of them is wrong. If a scenario is
  itself wrong, that is a versioned change to this file.

  Background:
    Given the walker "walker-anna" is signed in
    And the walker has a dog "Biscuit"
    And the walker scheduled a walk for "Biscuit"

  Scenario: A scheduled walk is started
    When the walk is started via startWalk
    Then the response status is 200
    And the walk status is "in_progress"
    And the walk carries a started_at

  Scenario: Only a scheduled walk can be started
    Given the walk was started via startWalk
    When the walk is started via startWalk
    Then the response status is 409
    And the problem body carries an error_code and message

  Scenario: A walk in progress is completed and its event is guaranteed
    Given the walk was started via startWalk
    When the walk is completed with notes "Biscuit found a stick" via completeWalk
    Then the response status is 200
    And the walk status is "completed"
    And the walk carries a completed_at and the notes
    And a "WalkCompleted" event is guaranteed to be published for the walk

  Scenario: Completion notes must be text
    When the walk is completed with notes that are not text via completeWalk
    Then the response status is 400
    And the problem body carries an error_code and message
    And the walk status is still "scheduled" when fetched via getWalk

  Scenario: Completing a walk with a report keeps its booking notes
    When the walk is completed with completion_notes "Biscuit found a stick" via completeWalk
    Then the response status is 200
    And the walk status is "completed"
    And the walk's completion_notes are "Biscuit found a stick"
    And the walk's booking notes are unchanged

  Scenario: Empty text on completion leaves the booking notes alone
    When the walk is completed with empty notes and completion_notes via completeWalk
    Then the response status is 200
    And the walk's booking notes are unchanged
    And the walk carries no completion_notes

  Scenario: A report is added to a completed walk
    Given the walk was completed via completeWalk
    When the walk's completion_notes are changed to "Very muddy, towel needed" via updateWalk
    Then the response status is 200
    And the walk status is "completed"
    And the walk's completion_notes are "Very muddy, towel needed"
    And the walk's booking notes are unchanged

  Scenario: A report can be corrected and cleared
    Given the walk was completed via completeWalk
    And the walk's completion_notes were changed to "Biscuit found a sock" via updateWalk
    When the walk's completion_notes are changed to "Biscuit found a stick" via updateWalk
    Then the walk's completion_notes are "Biscuit found a stick"
    And clearing the completion_notes with an empty string via updateWalk leaves the walk with none

  Scenario Outline: Only a completed walk has a report
    Given the walk was <state>
    When the walk's completion_notes are changed to "Too early" via updateWalk
    Then the response status is 409
    And the problem body carries an error_code and message

    Examples:
      | state                                          |
      | left scheduled                                 |
      | started via startWalk                          |
      | cancelled because "dog_unwell" via cancelWalk  |

  Scenario: The booking of a completed walk stays locked
    Given the walk was completed via completeWalk
    When the walk's booking notes and completion_notes are changed together via updateWalk
    Then the response status is 409
    And the walk carries no completion_notes when fetched via getWalk
    And the walk's booking notes are unchanged

  Scenario: A scheduled walk can be completed without being started
    When the walk is completed via completeWalk
    Then the response status is 200
    And the walk status is "completed"
    And the walk carries a completed_at but no started_at

  Scenario: Completion is a CloudEvents envelope
    Given the walk was started via startWalk
    When the walk is completed via completeWalk
    Then a "WalkCompleted" event is published on "walks.completed.v1"
    And the envelope carries specversion "1.0", a unique id and a time
    And the envelope source is /walks and its type is com.hungovercoders.walks.completed.v1
    And the envelope subject is the walk_id, with datacontenttype "application/json"
    And the data carries the walk_id, walker_id, scheduled_at, started_at, completed_at, duration_minutes and dog_ids
    And handlers dedupe on the envelope id, not the natural key

  Scenario: The completion and its event succeed or fail together
    Given event publication is unavailable
    When the walk is completed via completeWalk
    Then the response status is 200
    And the "WalkCompleted" event is published once publication recovers
    And no completed walk ever exists without its "WalkCompleted" event

  Scenario: A walk is cancelled for a reason and its event is guaranteed
    When the walk is cancelled because "client_request" via cancelWalk
    Then the response status is 200
    And the walk status is "cancelled"
    And the walk carries a cancelled_at and the cancellation_reason "client_request"
    And a "WalkCancelled" event is guaranteed to be published for the walk

  Scenario: Cancellation is a CloudEvents envelope too
    When the walk is cancelled because "bad_weather" via cancelWalk
    Then a "WalkCancelled" event is published on "walks.cancelled.v1"
    And the envelope carries specversion "1.0", a unique id and a time
    And the envelope source is /walks and its type is com.hungovercoders.walks.cancelled.v1
    And the envelope subject is the walk_id, with datacontenttype "application/json"
    And the data carries the walk_id, walker_id, scheduled_at, cancelled_at and reason
    And handlers dedupe on the envelope id, not the natural key

  Scenario Outline: A walk is only cancelled for a declared reason
    When the walk is cancelled because "<reason>" via cancelWalk
    Then the cancellation is accepted and records that reason
    And a reason outside this list is rejected with a 400

    Examples:
      | reason             | meaning                                             |
      | client_request     | the client asked for the walk to be cancelled       |
      | walker_unavailable | the walker could not make the walk                  |
      | bad_weather        | the weather made the walk unsafe or unpleasant      |
      | dog_unwell         | one of the dogs was not well enough to walk         |

  Scenario Outline: A closed walk stays closed
    Given the walk was <closed>
    When the walk is <attempted>
    Then the response status is 409
    And the problem body carries an error_code and message

    Examples:
      | closed                               | attempted                                      |
      | completed via completeWalk           | completed via completeWalk                     |
      | completed via completeWalk           | cancelled because "client_request" via cancelWalk |
      | cancelled because "dog_unwell" via cancelWalk | completed via completeWalk            |
      | cancelled because "dog_unwell" via cancelWalk | started via startWalk                 |

  Scenario: Every lifecycle event lands in the walk history
    Given the walk was started via startWalk
    When the walk is completed via completeWalk
    Then the history table walk_scheduled_events carries one row for the walk with its event_id, event_type, event_source, event_time, walk_id, walker_id, scheduled_at, duration_minutes and dog_ids
    And the history table walk_completed_events carries one row for the walk with its started_at and completed_at
    And replaying the same envelope id adds no second row

  Scenario: A cancellation lands in the walk history with its reason
    When the walk is cancelled because "walker_unavailable" via cancelWalk
    Then the history table walk_cancelled_events carries one row for the walk with its cancelled_at and reason
    And the history table walk_completed_events carries no row for the walk

  Scenario: A mistaken start is undone
    Given the walk was started via startWalk
    When the walk is reopened via reopenWalk
    Then the response status is 200
    And the walk status is "scheduled"
    And the walk carries no started_at when fetched via getWalk
    And no "WalkReopened" event is published for the walk

  Scenario: A mistaken completion is undone
    Given the walk was started via startWalk
    And the walk was completed with the report "Wrong button" via completeWalk
    When the walk is reopened via reopenWalk
    Then the response status is 200
    And the walk status is "in_progress"
    And the walk still carries its started_at
    And the walk carries no completed_at or completion_notes when fetched via getWalk
    And a "WalkReopened" event is guaranteed to be published for the walk

  Scenario Outline: A walk that was never started goes back to scheduled
    Given the walk was <closed>
    When the walk is reopened via reopenWalk
    Then the response status is 200
    And the walk status is "scheduled"
    And the walk carries no completed_at, cancelled_at or cancellation_reason when fetched via getWalk

    Examples:
      | closed                                         |
      | completed via completeWalk                     |
      | cancelled because "client_request" via cancelWalk |

  Scenario: A cancelled walk that was under way goes back to in progress
    Given the walk was started via startWalk
    And the walk was cancelled because "dog_unwell" via cancelWalk
    When the walk is reopened via reopenWalk
    Then the response status is 200
    And the walk status is "in_progress"

  Scenario: There is nothing to undo on a scheduled walk
    When the walk is reopened via reopenWalk
    Then the response status is 409
    And the problem body carries an error_code and message

  Scenario Outline: Undo is only offered for 10 minutes
    Given the walk was <changed>
    And <minutes> minutes have passed
    When the walk is reopened via reopenWalk
    Then the response status is <status>

    Examples:
      | changed                                        | minutes | status |
      | started via startWalk                          | 9       | 200    |
      | started via startWalk                          | 11      | 409    |
      | completed via completeWalk                     | 9       | 200    |
      | completed via completeWalk                     | 11      | 409    |
      | cancelled because "bad_weather" via cancelWalk | 11      | 409    |

  Scenario: A walk is not reopened for a dog that has left the roster
    Given the walk was cancelled because "client_request" via cancelWalk
    And the dog was archived via archiveDog
    When the walk is reopened via reopenWalk
    Then the response status is 409
    And the walk status is still "cancelled" when fetched via getWalk

  Scenario: Reopening is a CloudEvents envelope that names what it reverses
    Given the walk was cancelled because "bad_weather" via cancelWalk
    When the walk is reopened via reopenWalk
    Then a "WalkReopened" event is published on "walks.reopened.v1"
    And the envelope carries specversion "1.0", a unique id and a time
    And the envelope source is /walks and its type is com.hungovercoders.walks.reopened.v1
    And the envelope subject is the walk_id, with datacontenttype "application/json"
    And the data carries the walk_id, walker_id, scheduled_at, reopened_at, reversed_event_id and reversed_status
    And its reversed_event_id is that of the walk's "WalkCancelled" event, and its reversed_status is "cancelled"

  Scenario: The history keeps the mistake, its reversal and what really happened
    Given the walk was completed via completeWalk
    And the walk was reopened via reopenWalk
    When the walk is cancelled because "bad_weather" via cancelWalk
    Then the history table walk_reopened_events carries one row for the walk with its reopened_at, reversed_event_id and reversed_status
    And the history table walk_completed_events carries one row for the walk with that reversed_event_id as its event_id
    And the history table walk_cancelled_events carries one row for the walk with its cancelled_at and reason
