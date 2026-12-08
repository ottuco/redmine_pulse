# frozen_string_literal: true

require File.expand_path('../../../test/test_helper', __dir__)
require_relative 'support/world'

# Helpers shared by the integration tests.
module GlanceAssertions
  # A number must equal the length of the list its link opens: fetch that list as JSON, as the same
  # user (the REST API ignores the session, so the user's API key is sent), and compare the totals.
  def assert_matches_list(num, user, message = nil)
    Setting.rest_api_enabled = '1'
    path, query = num[:url].split('?', 2)
    get "#{path}.json?#{query}&limit=1", headers: { 'X-Redmine-API-Key' => user.api_key }

    assert_response :success, "the list of #{num[:url]} did not load"
    assert_equal num[:n], JSON.parse(response.body)['total_count'], message || "number and list differ for #{num[:url]}"
  end
end

Redmine::IntegrationTest.include GlanceAssertions
