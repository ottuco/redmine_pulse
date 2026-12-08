# frozen_string_literal: true

# Serves the page shell for every /glance path; the Vue app inside it does its own routing.
class GlanceController < ApplicationController
  before_action :require_login

  def show
    render html: '', layout: 'glance'
  end
end
