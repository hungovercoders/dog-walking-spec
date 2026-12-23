Feature: Closing an account
  As a dog walker
  I want to take a copy of my records and then have everything deleted
  So that I do not leave my clients' details behind when I stop

  These scenarios are acceptance criteria, not suggestions. An
  implementation that fails any of them is wrong. If a scenario is
  itself wrong, that is a versioned change to this file.

  Background:
    Given the walker "walker-anna" is signed in
    And the walker has a client "Alice Ahmed" with a dog "Biscuit"

  Scenario: A walker can take a copy of all their records first
    Given the walker has an archived client "Ben Brooks" with a dog "Mango"
    And the walker has a completed walk for "Biscuit"
    And another walker has a client, a dog and a walk of their own
    When the walker's records are listed via listClients, listDogs and listWalks with include_archived
    Then the copy carries both clients, both dogs and the walk
    And the copy carries nothing of the other walker's

  Scenario: Closing an account deletes everything held for the walker
    Given the walker has an archived client "Ben Brooks" with a dog "Mango"
    And the walker has a completed walk for "Biscuit"
    And the walker has an open walk for "Biscuit"
    When the account is closed via closeAccount
    Then the response status is 204
    And the walker's clients, dogs and walks are all gone
    And the walk history carries no row for the walker

  Scenario: Closing an account touches nobody else
    Given another walker has a client, a dog and a walk of their own
    When the account is closed via closeAccount
    Then the response status is 204
    And the other walker's client, dog and walk are still there

  Scenario: Closing an account twice is harmless
    Given the account was closed via closeAccount
    When the account is closed via closeAccount
    Then the response status is 204

  Scenario: A walker who comes back starts afresh
    Given the account was closed via closeAccount
    When the walker adds a client named "Cerys Cole" via createClient
    Then the response status is 201
    And the roster carries only "Cerys Cole"

  Scenario: Closing an account has to be meant
    When the account is closed via closeAccount without confirm
    Then the response status is 400
    And the problem body carries an error_code and message
    And the walker's client and dog are still there
