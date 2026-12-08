# frozen_string_literal: true

require_relative '../test_helper'

class PulsePageTest < Redmine::IntegrationTest
  def test_anonymous_is_sent_to_login
    get '/pulse'
    assert_redirected_to '/login?back_url=http%3A%2F%2Fwww.example.com%2Fpulse'
  end

  def test_logged_in_user_gets_the_shell
    log_user('jsmith', 'jsmith')
    get '/pulse/team'

    assert_response :success
    assert_select 'div#pulse[data-config]', 1
    assert_select 'link[rel=stylesheet][href*="plugin_assets/pulse/"][href*="pulse"]', 1
    assert_select 'script[type=module][src*="plugin_assets/pulse/"][src*="pulse"]', 1
    assert_select '#top-menu', 0
  end

  def test_shell_config_names_the_api_the_orbit_and_the_viewer
    log_user('jsmith', 'jsmith')
    get '/pulse'

    config = JSON.parse(css_select('div#pulse').first['data-config'])
    assert_equal '/pulse/api', config['api']
    assert_equal 'http://www.example.com/', config['orbit']
    assert_equal({ 'id' => 2, 'name' => 'John Smith' }, config['viewer'])
  end

  def test_top_menu_has_pulse_for_logged_in_users
    get '/'
    assert_select '#top-menu a[href="/pulse"]', 0

    log_user('jsmith', 'jsmith')
    get '/'
    assert_select '#top-menu a[href="/pulse"]', text: 'Pulse'
  end
end
