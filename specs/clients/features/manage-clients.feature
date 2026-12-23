Feature: Managing clients
  As a dog walker
  I want to keep a roster of the clients I walk for
  So that every walk I schedule is for a dog I know and a person I can reach

  These scenarios are acceptance criteria, not suggestions. An
  implementation that fails any of them is wrong. If a scenario is
  itself wrong, that is a versioned change to this file.

  Every operation needs the walker's session token in the bearer_auth
  header, and a walker only ever sees their own records.

  Background:
    Given the walker "walker-anna" is signed in

  Scenario: A client is added to the roster
    When the walker adds a client named "Alice Ahmed" via createClient
    Then the response status is 201
    And the client carries a client_id, the name, and created_at
    And the client's email, phone, address and notes are the ones given

  Scenario: A client can be fetched by its id
    Given the walker has a client "Alice Ahmed"
    When the client is fetched by client_id via getClient
    Then the response status is 200
    And the client carries the client_id, name, email, phone, address, notes and created_at

  Scenario: The roster lists every client of the walker, newest first
    Given the walker has a client "Alice Ahmed"
    And the walker has a client "Ben Brooks"
    When the roster is listed via listClients
    Then the response status is 200
    And the clients list carries "Ben Brooks" before "Alice Ahmed"

  Scenario: A client's details are updated in place
    Given the walker has a client "Alice Ahmed"
    When the client's phone is changed via updateClient
    Then the response status is 200
    And the client's phone is the new value
    And the client's name, email, address and notes are unchanged

  Scenario: Removing a client removes their dogs too
    Given the walker has a client "Alice Ahmed" with a dog "Biscuit"
    When the client is removed via deleteClient
    Then the response status is 204
    And fetching the client via getClient returns 404
    And fetching the dog via getDog returns 404

  Scenario: A client's optional details can be cleared
    Given the walker has a client "Alice Ahmed"
    When the client's email is cleared with an empty string via updateClient
    Then the response status is 200
    And the client carries no email
    And the client's name, phone, address and notes are unchanged

  Scenario: Empty optional details are the same as none
    When the walker adds a client with an empty phone, address and notes via createClient
    Then the response status is 201
    And the client carries no phone
    And the client carries no address
    And the client carries no notes

  Scenario: A client whose dog has an open walk is not removed
    Given the walker has a client "Alice Ahmed" with a dog "Biscuit"
    And the walker has an open walk for "Biscuit"
    When the client is removed via deleteClient
    Then the response status is 409
    And the problem body carries an error_code and message
    And fetching the client via getClient returns 200

  Scenario: A client's vet and emergency contact are recorded
    When the walker adds a client with a vet and an emergency contact via createClient
    Then the response status is 201
    And the client's vet_name, vet_phone, emergency_contact_name and emergency_contact_phone are the ones given

  Scenario: A client's vet and emergency contact can be changed and cleared
    Given the walker has a client "Alice Ahmed"
    When the client's vet_name and vet_phone are set via updateClient
    Then the response status is 200
    And the client's vet_name and vet_phone are the new values
    And clearing the vet_phone with an empty string via updateClient leaves the client with none

  Scenario: An archived client leaves the roster but keeps their record
    Given the walker has a client "Alice Ahmed" with a dog "Biscuit"
    When the client is archived via archiveClient
    Then the response status is 200
    And the client carries an archived_at
    And "Alice Ahmed" is not listed via listClients
    And "Alice Ahmed" is listed via listClients with include_archived
    And "Biscuit" is not listed via listDogs
    And "Biscuit" is listed via listDogs with include_archived

  Scenario: A restored client comes back with the dogs archived along with them
    Given the walker has a client "Alice Ahmed" with a dog "Biscuit"
    And the client has a dog "Rex"
    And the dog "Rex" was archived via archiveDog
    And the client was archived via archiveClient
    When the client is restored via restoreClient
    Then the response status is 200
    And the client carries no archived_at
    And "Alice Ahmed" is listed via listClients
    And "Biscuit" is listed via listDogs
    And "Rex" is not listed via listDogs

  Scenario: A client whose dog has an open walk is not archived
    Given the walker has a client "Alice Ahmed" with a dog "Biscuit"
    And the walker has an open walk for "Biscuit"
    When the client is archived via archiveClient
    Then the response status is 409
    And the problem body carries an error_code and message
    And "Alice Ahmed" is listed via listClients

  Scenario: An archived client can still be removed for good
    Given the walker has a client "Alice Ahmed" with a dog "Biscuit"
    And the client was archived via archiveClient
    When the client is removed via deleteClient
    Then the response status is 204
    And fetching the client via getClient returns 404
    And fetching the dog via getDog returns 404

  Scenario: Removing a client erases what was written about their walks
    Given the walker has a client "Alice Ahmed" with a dog "Biscuit"
    And the walker completed a walk for "Biscuit" with notes and completion_notes
    When the client is removed via deleteClient
    Then the response status is 204
    And the walk can still be fetched via getWalk, with no notes and no completion_notes

  Scenario: Another walker's client cannot be archived
    Given the walker "walker-omar" has a client "Priya Patel"
    When the walker "walker-anna" archives that client_id via archiveClient
    Then the response status is 404

  Scenario: The roster is only listed for a well-formed filter
    When the roster is listed via listClients with an include_archived that is not true or false
    Then the response status is 400
    And the problem body carries an error_code and message

  Scenario: Fetching an unknown client returns 404
    When an unknown client_id is fetched via getClient
    Then the response status is 404
    And the problem body carries an error_code and message

  Scenario: Another walker's client is not visible
    Given the walker "walker-omar" has a client "Priya Patel"
    When the walker "walker-anna" fetches that client_id via getClient
    Then the response status is 404
    And the walker "walker-anna" does not see "Priya Patel" via listClients

  Scenario: A request without a session token is rejected
    When the roster is listed via listClients without a bearer_auth token
    Then the response status is 401
    And the problem body carries an error_code and message

  Scenario Outline: A client must have a usable name and email
    When the walker adds a client with <problem> via createClient
    Then the response status is 400
    And the problem body carries an error_code and message

    Examples:
      | problem                             |
      | a blank name                        |
      | an email that is not an email address |
      | a name of 101 characters            |
      | an email of 255 characters          |
      | a phone of 33 characters            |
      | an address of 501 characters        |
      | notes of 4001 characters            |
      | a vet_name of 101 characters        |
      | a vet_phone of 33 characters        |
      | an emergency_contact_name of 101 characters |
      | an emergency_contact_phone of 33 characters |

  Scenario: A client at the limits is accepted
    When the walker fills in every field of a client as far as it goes via createClient
    Then the response status is 201
    And the client can be fetched with all of it via getClient
