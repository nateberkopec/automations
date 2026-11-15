require "net/http"
require "json"
require "uri"
require "time"
require "tzinfo"

module Automations
  class RainAlert
    def initialize(environment: ENV, output: $stdout, dry_run: true)
      @latitude, @longitude, @topic, @timezone, @model = %w[LATITUDE LONGITUDE NTFY_TOPIC TIMEZONE WEATHER_MODEL].map do |name|
        value = environment.fetch(name)
        raise ArgumentError, "Missing #{name}" if value.empty?
        value
      end
      @snitch_id = environment["SNITCH_ID"]
      @output = output
      @dry_run = dry_run
    end

    def call
      now = TZInfo::Timezone.get(@timezone).now
      uri = URI("https://api.open-meteo.com/v1/forecast")
      uri.query = URI.encode_www_form(latitude: @latitude, longitude: @longitude,
        hourly: "precipitation", timezone: @timezone, models: @model, forecast_days: 3)
      weather = JSON.parse(with_retries { successful_response(Net::HTTP.get_response(uri)) }.body)
      hourly = weather.fetch("hourly")
      current_hour = hourly.fetch("time").index(now.strftime("%Y-%m-%dT%H:00"))
      raise "Forecast does not include the current hour" unless current_hour
      precipitation = hourly.fetch("precipitation")[current_hour, 24]
      raise "Forecast does not include 24 hours of precipitation" unless precipitation&.length == 24 && precipitation.all? { |value| value.is_a?(Numeric) }
      hours_until = precipitation.find_index { |value| value > 0.0 }
      @output.puts("Mode: #{@dry_run ? "dry-run" : "apply"}")
      if hours_until
        time = (now + 3600 * hours_until).strftime("%-I%p").downcase
        timing = case hours_until
        when 0 then "now"
        when 1 then "in 1 hour at #{time}"
        else "in #{hours_until} hours at #{time}"
        end
        notification = "Rain expected #{timing}. Cover the bike!"
        unless @dry_run
          notify_uri = URI("https://ntfy.sh/#{@topic}")
          request = Net::HTTP::Post.new(notify_uri)
          request.body = notification
          with_retries { successful_response(Net::HTTP.start(notify_uri.hostname, notify_uri.port, use_ssl: true) { |http| http.request(request) }) }
        end
        @output.puts("#{@dry_run ? "Would notify" : "Notification sent"}: #{notification}")
      else
        @output.puts("No rain expected in the next 24 hours.")
      end
      unless @dry_run || @snitch_id.to_s.empty?
        with_retries { successful_response(Net::HTTP.get_response(URI("https://nosnch.in/#{@snitch_id}"))) }
        @output.puts("Pinged Dead Man's Snitch.")
      end
    end

    private

    def with_retries(attempts: 3)
      yield
    rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError
      attempts -= 1
      raise if attempts.zero?
      sleep 10
      retry
    end

    def successful_response(response)
      raise "HTTP request failed (#{response.code})" unless response.is_a?(Net::HTTPSuccess)
      response
    end
  end
end
