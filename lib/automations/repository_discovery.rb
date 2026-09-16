require "date"
require "time"

module Automations
  class RepositoryDiscovery
    REPOSITORY_LIMIT = 100
    VIEWER_QUERY = "query { viewer { createdAt login } }"
    QUERY = <<~GRAPHQL
      query($from: DateTime!, $to: DateTime!, $maxRepositories: Int!) {
        viewer {
          contributionsCollection(from: $from, to: $to) {
            commitContributionsByRepository(maxRepositories: $maxRepositories) {
              repository { nameWithOwner isPrivate viewerHasStarred }
              contributions(first: 1) { totalCount }
            }
          }
        }
      }
    GRAPHQL

    Result = Data.define(:repositories, :private_repositories_checked)

    def initialize(client:, now: Time.now.utc, progress: nil)
      @client = client
      @now = now
      @progress = progress
    end

    def call
      repositories = public_contribution_repositories
      private_repositories = all_private_repositories
      @progress&.call("Checking #{private_repositories.length} accessible private repositories for authored commits")
      private_repositories.each_with_index do |repository, index|
        name = repository.fetch("full_name")
        if @client.authored_commit?(name, viewer.fetch("login"))
          repositories[name] = {
            "nameWithOwner" => name,
            "isPrivate" => true,
            "viewerHasStarred" => @client.starred?(name)
          }
        end
        checked = index + 1
        @progress&.call("Checked #{checked}/#{private_repositories.length} private repositories") if (checked % 50).zero? || checked == private_repositories.length
      end
      Result.new(repositories.values.sort_by { |repository| repository.fetch("nameWithOwner").downcase }, private_repositories.length)
    end

    private

    def public_contribution_repositories
      repositories = {}
      each_year do |from, to|
        contributions = contributions_for(from, to)
        if contributions.length == REPOSITORY_LIMIT
          raise "Discovery reached GitHub's #{REPOSITORY_LIMIT}-repository yearly limit for #{from.year}; refusing partial results"
        end

        contributions.each do |contribution|
          repository = contribution.fetch("repository")
          repositories[repository.fetch("nameWithOwner")] = repository unless repository.fetch("isPrivate")
        end
      end
      repositories
    end

    def all_private_repositories
      repositories = []
      page = 1
      loop do
        batch = @client.private_repositories(page: page)
        repositories.concat(batch)
        break if batch.length < REPOSITORY_LIMIT

        page += 1
      end
      repositories
    end

    def each_year
      created_at = Time.iso8601(viewer.fetch("createdAt"))
      from = Time.utc(created_at.year, created_at.month, created_at.day)
      while from < @now
        boundary = Time.utc(from.year + 1, 1, 1)
        to = [boundary - 1, @now].min
        yield from, to
        from = boundary
      end
    end

    def contributions_for(from, to)
      variables = {from: from.iso8601, to: to.iso8601, maxRepositories: REPOSITORY_LIMIT}
      data = @client.graphql(QUERY, variables)
      data.fetch("viewer").fetch("contributionsCollection").fetch("commitContributionsByRepository")
    end

    def viewer
      @viewer ||= @client.graphql(VIEWER_QUERY).fetch("viewer")
    end
  end
end
