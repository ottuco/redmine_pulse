# frozen_string_literal: true

module Glance
  # The nested-set join from a ticket to the tickets below it, in any project. It adds the ancestor as the table
  # `initiatives` (the alias the callers group and filter on), so a query on `issues` reads as "a ticket below
  # `initiatives`". One copy, for History (a ticket and its sub-tickets) and Initiatives (sub-tickets only).
  module Family
    # `inclusive: true` also joins each ticket to itself.
    def self.join(inclusive: false)
      lft, rgt = inclusive ? %w[<= >=] : %w[< >]
      'INNER JOIN issues initiatives ON initiatives.root_id = issues.root_id ' \
        "AND initiatives.lft #{lft} issues.lft AND initiatives.rgt #{rgt} issues.rgt"
    end
  end
end
