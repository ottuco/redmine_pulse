# frozen_string_literal: true

require 'digest/sha1'

module Glance
  # A page's payload per viewer, kept in Rails.cache for `cache_minutes`, and the forced recount that skips it.
  #
  # The entry is the payload Hash (plain values, never a Scope), the time it was computed and what it was
  # computed under: the viewer's day, the settings digest and the plugin version. An entry that differs in any
  # of them, or is older than cache_minutes, is stale and is overwritten under the same key. The key holds only
  # what picks a payload: the viewer, the page, the normalised params, the viewer's time zone and the language
  # (the payload carries translated labels). `refresh` is not part of it. Nothing varying (a date, a digest)
  # goes in the key: Rails' FileStore deletes an expired file only when its key is read again, so a key that
  # changes every day would leave a file nobody reads, per viewer, page and filter, every day.
  #
  # A forced recount is allowed once an entry is REFRESH_AFTER seconds old, so a viewer (or a script) that
  # asks for a recount on every request still costs one computation a minute per page, params and viewer.
  # The payload's meta carries `computed_at` and `refresh_after` (nil once a recount is allowed).
  #
  # Any change to the entry's shape (the fields it holds, or how the payload is laid out) must bump the `v1` in
  # the key: an entry of another shape under the same key would be read by code that does not expect it.
  # `changed?` is checked before any other field of an entry is read, so an entry from another plugin version
  # is dropped before its shape matters.
  class Cache
    REFRESH_AFTER = 60 # seconds

    # Returns the payload Hash the block computes (or the cached one) with meta.computed_at and meta.refresh_after.
    # The block runs only when nothing fresh is cached, or when `force` asks for a recount that is allowed.
    # `settings` lets a caller that already parsed them share one instance.
    def self.fetch(user:, page:, params:, force: false, settings: Settings.current, &block)
      new(user, page, params, settings).fetch(force: force, &block)
    end

    def initialize(user, page, params, settings)
      @user = user
      @page = page.to_s
      @params = params.to_h.to_h { |name, value| [name.to_s, value.to_s] }.reject { |_name, value| value.empty? }
      @settings = settings
    end

    def fetch(force:)
      now = Time.now.utc
      entry = Rails.cache.read(key)
      entry = nil if entry && (changed?(entry) || stale?(entry, now) || (force && refreshable?(entry, now)))
      entry ||= compute(now) { yield }
      with_times(entry, now)
    end

    private

    def compute(now)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      entry = { computed_at: now.to_f, payload: yield }.merge(made_under)
      Rails.cache.write(key, entry, expires_in: ttl)
      ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
      Rails.logger.info "glance: #{@page} computed in #{ms} ms for user #{@user.id}"
      entry
    end

    # Older than cache_minutes (the store expires it too; this holds when its clock differs), or from the future.
    def stale?(entry, now)
      age = now.to_f - entry[:computed_at]
      age.negative? || age >= ttl
    end

    # What the payload depends on besides the key and the age.
    def made_under
      { today: @user.today.iso8601, settings: @settings.digest, version: Redmine::Plugin.find(:glance).version }
    end

    def changed?(entry)
      made_under.any? { |name, value| entry[name] != value }
    end

    def refreshable?(entry, now)
      now.to_f - entry[:computed_at] >= REFRESH_AFTER
    end

    def with_times(entry, now)
      payload = entry[:payload]
      computed_at = Time.at(entry[:computed_at]).utc
      refresh_after = computed_at + REFRESH_AFTER
      times = { computed_at: computed_at.iso8601, refresh_after: refresh_after > now ? refresh_after.iso8601 : nil }
      payload.merge(meta: payload[:meta].merge(times))
    end

    def ttl
      @settings.cache_minutes * 60
    end

    def key
      @key ||= "glance/v1/#{@user.id}/#{@page}/#{Digest::SHA1.hexdigest(digest_parts.join("\n"))}"
    end

    def digest_parts
      [@params.sort.map { |name, value| "#{name}=#{value}" }.join('&'), @user.time_zone&.name.to_s, I18n.locale.to_s]
    end
  end
end
