require "json"
require "net/http"
require "uri"

module Automations
  class GitHubClient
    API_URI = URI("https://api.github.com")

    class Error < RuntimeError
      attr_reader :status

      def initialize(status, message)
        @status = status
        super("GitHub API #{status}: #{message}")
      end
    end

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

    def private_repositories(page:)
      get("/user/repos?visibility=private&affiliation=owner,collaborator,organization_member&per_page=100&page=#{page}")
    end

    def authored_commit?(name_with_owner, login)
      commits = get("#{repository_path(name_with_owner)}/commits?author=#{escape(login)}&per_page=1")
      commits.any?
    rescue Error => error
      return false if error.status == 409 && error.message.end_with?("Git Repository is empty.")

      raise
    end

    def starred?(name_with_owner)
      get("/user/starred/#{escaped_name(name_with_owner)}")
      true
    rescue Error => error
      return false if error.status == 404

      raise
    end

    def put(path)
      request(Net::HTTP::Put, path)
    end

    private

    def get(path)
      request(Net::HTTP::Get, path)
    end

    def repository_path(name_with_owner)
      "/repos/#{escaped_name(name_with_owner)}"
    end

    def escaped_name(name_with_owner)
      name_with_owner.split("/", 2).map { |part| escape(part) }.join("/")
    end

    def escape(value)
      URI.encode_www_form_component(value)
    end

    def request(request_class, path, body = nil)
      request = request_class.new(path)
      request["Accept"] = "application/vnd.github+json"
      request["Authorization"] = "Bearer #{@token}"
      request["X-GitHub-Api-Version"] = "2022-11-28"
      request["User-Agent"] = "nateberkopec-automations"
      request["Content-Type"] = "application/json"
      request.body = JSON.generate(body) if body
      response = @transport.start(
        API_URI.host,
        API_URI.port,
        use_ssl: true,
        open_timeout: 10,
        read_timeout: 30
      ) { |http| http.request(request) }
      return {} if response.code.to_i == 204

      parsed = JSON.parse(response.body)
      return parsed if response.code.to_i.between?(200, 299)

      raise Error.new(response.code.to_i, parsed["message"] || response.body)
    rescue JSON::ParserError
      raise "GitHub API #{response.code} returned invalid JSON"
    end
  end
end
