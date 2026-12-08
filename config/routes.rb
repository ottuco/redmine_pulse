# frozen_string_literal: true

# The data the page shows. Above the page route, which would otherwise answer these paths with the shell.
get 'glance/api/overview', to: 'glance_api#overview', as: :glance_api_overview
get 'glance/api/initiatives', to: 'glance_api#initiatives', as: :glance_api_initiatives
get 'glance/api/team', to: 'glance_api#team', as: :glance_api_team

# The page shell; the app inside it does its own routing. Never /glance/api/*: a wrong data path is a 404.
get 'glance(/*path)', to: 'glance#show', as: :glance, constraints: { path: %r{(?!api(?:/|$)).*} }
