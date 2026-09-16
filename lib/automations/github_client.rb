require "json"
require "net/http"
require "uri"

module Automations
  class GitHubClient
    API_URI = URI("https://api.github.com")

    def initialize(token:, transport: Net::HTTP)
      raise ArgumentError, "GH_TOKEN or AUTOMATIONS_GITHUB_TOKEN is required" if token.to_s.empty?

      @token = token
      @transport = transport
    end

    def graphql(query, variables = {})
      response = request(Net::HTTP::Post, "/graphql", {query: query, variables: variables})
      errors = response["errors"]
      raise "GitHub GraphQL error: #{errors.map { |error| error.fetch("message") }.join("; ")}" if errors&.any?

      response.fetch("data")
    end

    def put(path)
      request(Net::HTTP::Put, path)
    end

    private

    def request(request_class, path, body = nil)
      request = request_class.new(path)
      request["Accept"] = "application/vnd.github+json"
      request["Authorization"] = "Bearer #{@token}"
      request["X-GitHub-Api-Version"] = "2022-11-28"
      request["User-Agent"] = "nateberkopec-automations"
      request["Content-Type"] = "application/json"
      request.body = JSON.generate(body) if body
      response = @transport.start(API_URI.host, API_URI.port, use_ssl: true) { |http| http.request(request) }
      return {} if response.code.to_i == 204

      parsed = JSON.parse(response.body)
      return parsed if response.code.to_i.between?(200, 299)

      raise "GitHub API #{response.code}: #{parsed["message"] || response.body}"
    rescue JSON::ParserError
      raise "GitHub API #{response.code} returned invalid JSON"
    end
  end
end
