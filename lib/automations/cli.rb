require "optparse"
require_relative "../automations"

module Automations
  class CLI
    def initialize(arguments, output: $stdout, error: $stderr, environment: ENV)
      @arguments = arguments
      @output = output
      @error = error
      @environment = environment
    end

    def run
      command = @arguments.shift
      return usage("Unknown command: #{command.inspect}") unless command == "star-contributed-repos"

      dry_run = parse_options
      token = @environment["AUTOMATIONS_GITHUB_TOKEN"] || @environment["GH_TOKEN"]
      client = GitHubClient.new(token: token)
      discovery = RepositoryDiscovery.new(client: client, progress: @error.method(:puts))
      result = StarContributedRepos.new(client: client, discovery: discovery, dry_run: dry_run).call
      print_result(result, dry_run)
      0
    rescue OptionParser::ParseError, ArgumentError, KeyError, RuntimeError => error
      @error.puts("ERROR: #{error.message}")
      1
    end

    private

    def parse_options
      dry_run = true
      OptionParser.new do |options|
        options.banner = "Usage: automations star-contributed-repos [--apply]"
        options.on("--apply", "Star repositories (default is dry-run)") { dry_run = false }
      end.parse!(@arguments)
      dry_run
    end

    def print_result(result, dry_run)
      verb = dry_run ? "Would star" : "Newly starred"
      @output.puts("Mode: #{dry_run ? "dry-run" : "apply"}")
      @output.puts("Private repositories checked: #{result.private_repositories_checked}")
      @output.puts("Repositories with authored commits: #{result.discovered} (#{result.public_discovered} public, #{result.private_discovered} private)")
      @output.puts("Already starred: #{result.already_starred.length}")
      @output.puts("#{verb}: #{result.newly_starred.length}")
      result.newly_starred.each { |name| @output.puts("- #{name}") }
    end

    def usage(message)
      @error.puts(message)
      @error.puts("Usage: automations star-contributed-repos [--apply]")
      1
    end
  end
end
