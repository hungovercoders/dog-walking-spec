Feature: Walks that repeat every week
  As a dog walker
  I want to book a client's regular walks once
  So that I do not book the same walk again every week

  These scenarios are acceptance criteria, not suggestions. An
  implementation that fails any of them is wrong. If a scenario is
  itself wrong, that is a versioned change to this file.

  A series books the same walk on the same weekdays. Its walks are ordinary
  walks, made 8 weeks ahead. "Next Monday" is the first Monday after today in
  the series' time_zone, and week 1 is the week that starts on it.

  Background:
    Given the walker "walker-anna" is signed in
    And the walker has a dog "Biscuit"
    And the walker has a dog "Rex"

  Scenario: A series books its first 8 weeks at once
    When the walker books "Biscuit" on "monday, wednesday" at "09:00" from next Monday via createSeries
    Then the response status is 201
    And the series carries a series_id, the weekdays, start_time, time_zone, duration_minutes, dog_ids, notes, start_date, no pauses and created_at
    And there are 16 walks of the series, each scheduled at "09:00" in its time_zone with the series_id, the duration_minutes, dog_ids and notes
    And a "WalkScheduled" event is guaranteed to be published for each of them

  Scenario: A series stops at its end_date
    When the walker books "Biscuit" on "monday, wednesday" at "09:00" from next Monday with an end_date on the Monday of week 2 via createSeries
    Then the response status is 201
    And there are 3 walks of the series

  Scenario: More walks are made as the days pass
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    When week 2 of the series is over
    Then there are 10 walks of the series
    And a "WalkScheduled" event is guaranteed to be published for each of them

  Scenario: A walk stays at the same time on the clock when the clocks change
    When the walker books "Biscuit" on "monday" at "09:00" in "Europe/London" from the Monday before the clocks next change via createSeries
    Then the response status is 201
    And the first 2 walks of the series are both at "09:00" in "Europe/London", but an hour apart on the UTC clock

  Scenario: No walk is made for a time already past
    When the walker books "Biscuit" on every weekday at "00:00" from a week ago via createSeries
    Then the response status is 201
    And every walk of the series is still to come

  Scenario: A walk of a series is started and completed like any other
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    When the first walk of the series is started via startWalk and completed via completeWalk
    Then the response status is 200
    And a "WalkCompleted" event is guaranteed to be published for the walk

  Scenario: Changing one walk leaves the others
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    When the walk of week 2 is moved to "11:00" via updateWalk
    Then the response status is 200
    And the walks of weeks 1 and 3 are still at "09:00"

  Scenario: Cancelling one walk leaves the others, and it is not made again
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    And the walk of week 2 was cancelled because "client_request" via cancelWalk
    When week 1 of the series is over
    Then week 2 has no scheduled walk
    And the walks of weeks 1 and 3 are still at "09:00"

  Scenario: This walk and all later ones are changed
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    When the start_time is changed to "10:30" from the Monday of week 3 via updateSeries
    Then the response status is 200
    And the walks of weeks 1 and 2 are still at "09:00"
    And the walks of weeks 3 to 8 are at "10:30"
    And a "WalkRescheduled" event is guaranteed to be published for each of the walks of weeks 3 to 8

  Scenario: Later changes reach the walks not made yet
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    And the dog_ids were changed to "Biscuit" and "Rex", the duration_minutes to 60 and the notes to "Both dogs now" from the Monday of week 3 via updateSeries
    When week 2 of the series is over
    Then the walks of weeks 3 to 10 are 60 minutes for "Biscuit" and "Rex" with the notes "Both dogs now"

  Scenario: The weekdays of a series are changed
    Given the walker booked "Biscuit" on "monday, wednesday" at "09:00" from next Monday
    When the weekdays are changed to "monday, friday" from the Monday of week 3 with the reason "walker_unavailable" via updateSeries
    Then the response status is 200
    And the scheduled walks of week 2 are on "monday, wednesday"
    And the scheduled walks of week 3 are on "monday, friday"
    And the Wednesday walk of week 3 is cancelled with the reason "walker_unavailable" and its "WalkCancelled" event is guaranteed

  Scenario: A walk changed on its own keeps its change
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    And the walk of week 3 was moved to "11:00" via updateWalk
    When the start_time is changed to "10:30" from the Monday of week 2 via updateSeries
    Then the walk of week 3 is still at "11:00"
    And the walks of weeks 4 to 8 are at "10:30"

  Scenario: Started and closed walks never change
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    And the walk of week 1 was started via startWalk
    And the walk of week 2 was completed via completeWalk
    When the series is ended from next Monday because "client_request" via endSeries
    Then the response status is 200
    And the walk of week 1 is still "in_progress"
    And the walk of week 2 is still "completed"
    And the walks of weeks 3 to 8 are cancelled

  Scenario: This walk and all later ones are cancelled
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    When the series is ended from the Monday of week 3 because "client_request" via endSeries
    Then the response status is 200
    And the series carries an end_date the day before
    And the walks of weeks 1 and 2 are still at "09:00"
    And the walks of weeks 3 to 8 are cancelled with the reason "client_request"
    And a "WalkCancelled" event is guaranteed to be published for each of the walks of weeks 3 to 8

  Scenario: An ended series makes no more walks
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    And the series was ended from the Monday of week 3 because "client_request" via endSeries
    When week 4 of the series is over
    Then there are 2 scheduled walks of the series

  Scenario: A series is paused for a holiday
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    When the series is paused from the Monday of week 2 to the Sunday of week 3 because "client_request" via pauseSeries
    Then the response status is 200
    And the series carries the pause, with its from and to
    And the walks of weeks 2 and 3 are cancelled with the reason "client_request"
    And the walks of weeks 1 and 4 are still at "09:00"

  Scenario: A pause also covers walks not made yet
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    And the series was paused from the Monday of week 9 to the Sunday of week 9 because "walker_unavailable" via pauseSeries
    When week 2 of the series is over
    Then week 9 has no scheduled walk
    And the walk of week 10 is at "09:00"

  Scenario: A paused series is taken up again early
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    And the series was paused from the Monday of week 2 to the Sunday of week 4 because "client_request" via pauseSeries
    When the series is resumed from the Monday of week 4 via resumeSeries
    Then the response status is 200
    And weeks 2 and 3 have no scheduled walk
    And the walk of week 4 is at "09:00"

  Scenario: An end_date can be taken away again
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday with an end_date on the Monday of week 2
    When the end_date is cleared with an empty string from next Monday via updateSeries
    Then the response status is 200
    And the series carries no end_date
    And there are 8 walks of the series

  Scenario: Series are listed until they have ended
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    And the walker booked "Rex" on "tuesday" at "08:00" from a month ago with an end_date a week ago
    When the series are listed via listSeries
    Then the response status is 200
    And the series list carries the "Biscuit" series but not the "Rex" series
    And both are listed when include_ended is true

  Scenario Outline: A series that has ended cannot be changed
    Given the walker booked "Rex" on "tuesday" at "08:00" from a month ago with an end_date a week ago
    When the ended series is <changed>
    Then the response status is 409
    And the problem body carries an error_code and message

    Examples:
      | changed                  |
      | changed via updateSeries |
      | ended via endSeries      |
      | paused via pauseSeries   |
      | resumed via resumeSeries |

  Scenario Outline: A dog with a series that has not ended stays on the roster
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    And every walk of the series was cancelled on its own because "dog_unwell" via cancelWalk
    When the dog "Biscuit" is <removed>
    Then the response status is 409
    And the problem body carries an error_code and message

    Examples:
      | removed                 |
      | archived via archiveDog |
      | removed via deleteDog   |

  Scenario Outline: A series must be usable
    When the walker books a series with <problem> via createSeries
    Then the response status is 400
    And the problem body carries an error_code and message

    Examples:
      | problem                                       |
      | no weekdays                                   |
      | the same weekday twice                        |
      | a day that is not one of monday, tuesday, wednesday, thursday, friday, saturday and sunday |
      | a start_time of 24:00                         |
      | a time_zone that does not exist               |
      | an end_date before the start_date             |
      | no dog_ids                                    |
      | a dog_id that is not one of the walker's dogs |
      | a dog_id of an archived dog                   |
      | a duration_minutes of 0                       |
      | a duration_minutes of 1441                    |
      | notes of 4001 characters                      |

  Scenario Outline: A series is only changed in a usable way
    Given the walker booked "Biscuit" on "monday" at "09:00" from next Monday
    When the series is <changed>
    Then the response status is 400
    And the problem body carries an error_code and message

    Examples:
      | changed                                                         |
      | given no weekdays via updateSeries                              |
      | given another walker's dog via updateSeries                     |
      | changed from a day later than the walks made so far via updateSeries |
      | given an end_date before its start_date via updateSeries        |
      | ended for a reason that is not declared via endSeries           |
      | paused with a to before its from via pauseSeries                |

  Scenario: Another walker's series is not visible
    Given the walker "walker-omar" booked their dog "Mango" on "monday" at "09:00" from next Monday
    When the walker "walker-anna" fetches that series_id via getSeries
    Then the response status is 404
    And the walker "walker-anna" does not see that series via listSeries

  Scenario: Series need a session token
    When the series are listed via listSeries without a bearer_auth token
    Then the response status is 401
    And the problem body carries an error_code and message
