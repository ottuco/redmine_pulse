# frozen_string_literal: true

# Serves the page shell for every /pulse path; the Vue app inside it does its own routing.
class PulseController < ApplicationController
  before_action :require_login

  def show
    render html: '', layout: 'pulse'
  end
end
