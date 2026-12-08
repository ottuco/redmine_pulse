# frozen_string_literal: true

require_relative '../test_helper'

class GlancePageTest < Redmine::IntegrationTest
  def test_anonymous_is_sent_to_login
    get '/glance'
    assert_redirected_to '/login?back_url=http%3A%2F%2Fwww.example.com%2Fglance'
  end

  def test_logged_in_user_gets_the_shell
    log_user('jsmith', 'jsmith')
    get '/glance/team'

    assert_response :success
    assert_select 'div#glance[data-config]', 1
    assert_select 'link[rel=stylesheet][href*="plugin_assets/glance/"][href*="glance"]', 1
    assert_select 'script[type=module][src*="plugin_assets/glance/"][src*="glance"]', 1
    assert_select '#top-menu', 0
  end

  def test_shell_config_names_the_api_the_home_and_the_viewer
    log_user('jsmith', 'jsmith')
    get '/glance'

    config = JSON.parse(css_select('div#glance').first['data-config'])
    assert_equal '/glance/api', config['api']
    assert_equal 'http://www.example.com/', config['home']
    assert_equal({ 'id' => 2, 'name' => 'John Smith' }, config['viewer'])
  end

  def test_top_menu_has_glance_for_logged_in_users
    get '/'
    assert_select '#top-menu a[href="/glance"]', 0

    log_user('jsmith', 'jsmith')
    get '/'
    assert_select '#top-menu a[href="/glance"]', text: 'Glance'
  end
end
