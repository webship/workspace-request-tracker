@site
Feature: The tickets of the site
  A first feature of a Request Tracker site of the Webship Workspace, placed by the testing setup: a developer reads the
  sample queue's tickets and works a ticket of its own, which goes after the scenario, and a viewer is refused the
  private queue's ticket. It passes on a site built with --install --add-users --sample-content; add your own features
  beside it.

  Scenario: A developer reads the sample queue
    Given I am a logged in user with the "developer" user
    When I open the tickets of the queue "Webship site"
    Then the ticket list should show "The login page does not keep the user name"
    And the ticket list should not show "Attachments larger than 2 MB fail"
    When I open the ticket "The login page does not keep the user name"
    Then the status of the ticket should be "open"
    And the owner of the ticket should be "developer"

  Scenario: A developer works a ticket of its own
    Given there is a ticket "Webship test site"
    And I am a logged in user with the "developer" user
    When I open the ticket "Webship test site"
    And I take the ticket
    And I reply "Checked on the test site" to the ticket
    Then the ticket should show the reply "Checked on the test site" by "developer"
    And the status of the ticket should be "open"

  @js-off
  Scenario: A viewer is refused the private queue's ticket
    Given I am a logged in user with the "viewer" user
    Then I should be refused the ticket "The release checklist of the site"
