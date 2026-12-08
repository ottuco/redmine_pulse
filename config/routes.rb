# frozen_string_literal: true

# The page shell; the app inside it does its own routing below /pulse.
get 'pulse(/*path)', to: 'pulse#show', as: :pulse
