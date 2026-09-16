require "date"
require "time"

module Automations
  class RepositoryDiscovery
    REPOSITORY_LIMIT = 100
    VIEWER_QUERY = "query { viewer { createdAt } }"
    QUERY = <<~GRAPHQL
      query($from: DateTime!, $to: DateTime!, $maxRepositories: Int!) {
        viewer {
          contributionsCollection(from: $from, to: $to) {
            commitContributionsByRepository(maxRepositories: $maxRepositories) {
              repository { nameWithOwner viewerHasStarred }
              contributions(first: 1) { totalCount }
            }
          }
        }
      }
    GRAPHQL

    def initialize(client:, now: Time.now.utc)
      @client = client
      @now = now
    end

    def call
      repositories = {}
      each_year do |from, to|
        contributions = contributions_for(from, to)
        if contributions.length == REPOSITORY_LIMIT
          raise "Discovery reached GitHub's #{REPOSITORY_LIMIT}-repository yearly limit for #{from.year}; refusing partial results"
        end

        contributions.each do |contribution|
          repository = contribution.fetch("repository")
          repositories[repository.fetch("nameWithOwner")] = repository
        end
      end
      repositories.values.sort_by { |repository| repository.fetch("nameWithOwner").downcase }
    end

    private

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
