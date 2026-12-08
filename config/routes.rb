# frozen_string_literal: true

# The data the page shows. Above the page route, which would otherwise answer these paths with the shell.
get 'pulse/api/overview', to: 'pulse_api#overview', as: :pulse_api_overview
get 'pulse/api/initiatives', to: 'pulse_api#initiatives', as: :pulse_api_initiatives
get 'pulse/api/team', to: 'pulse_api#team', as: :pulse_api_team

# The page shell; the app inside it does its own routing. Never /pulse/api/*: a wrong data path is a 404.
get 'pulse(/*path)', to: 'pulse#show', as: :pulse, constraints: { path: %r{(?!api(?:/|$)).*} }
