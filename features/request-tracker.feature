Feature: The Request Tracker plugin on the dashboard
  Once the plugin is activated and installed, the sites folders offer the Request Tracker builder, each AI folder lists the
  items of its kind the plugin ships, the Plugins page lists the plugin with its settings, and the project rows of
  sites and code folders carry the RT menu of tickets once a Request Tracker is connected.

  # Settings lists every plugin that was added; the package and what the plugin ships are on its own page.
  Scenario: Settings lists the plugin, and its own page names its package, what it ships and its settings
    Given I am on "/settings"
     Then I should see "Request Tracker"
     When I go to "/settings/plugin/request-tracker"
     Then I should see "@webship.co/workspace-request-tracker"
      And I should see "cmd-request-tracker-project.sh"
      And I should see "request-tracker-site-builder"
      And I should see "Writes to Request Tracker (tickets as work items)"

  Scenario: A sites folder offers the Request Tracker builder
    Given I am on "/dev"
     Then "option[value='cmd-request-tracker-project.sh']" should be attached

  # The AI folders are searched by name: with every plugin on, a folder lists more than one page of items.
  Scenario: The AI Agents folder lists the agents the plugin ships
    Given I am on "/ai-agents?q=request-tracker-"
     Then I should see "request-tracker-site-builder"
      And I should see "request-tracker-tester"
      And I should see "request-tracker-issue-worker"

  Scenario: The AI Skills folder lists the skill the plugin ships
    Given I am on "/ai-skills?q=request-tracker-scenarios"
     Then I should see "request-tracker-scenarios"

  Scenario: The AI Commands folder lists the command the plugin ships
    Given I am on "/ai-commands?q=request-tracker-test"
     Then I should see "request-tracker-test"

  Scenario: The AI Prompts folder lists the prompts the plugin ships
    Given I am on "/ai-prompts?q=request-tracker-"
     Then I should see "request-tracker-build-and-test"
      And I should see "request-tracker-issue-to-branch"

  # The tickets as work items (@webship.co/workspace-tracker). The list asks RT again when its View or its filter
  # changes, and Enter submits it. It needs an RT with a token, a default queue and a project in the dev folder: CI has
  # none, so it skips this, saying why.
  @needs-setting-request-tracker-token @needs-setting-request-tracker-default_scope @needs-project-dev
  Scenario: The ticket list follows its View and its filter
    Given I am on "/dev"
     When I click on the element ".act-menu-request-tracker > button"
      And I click on the element ".act-menu-request-tracker a[hx-get*='/tracker/list/']"
     Then eventually I should see "All open tickets ·" within 30 seconds
     When I select "My tickets" from "view"
     Then eventually I should see "My tickets ·" within 30 seconds
     When I fill in "q" with "#1"
      And I press the key "Enter" on the element "input[name=q]"
     Then eventually I should see "Request Tracker ticket #1 ·" within 30 seconds
