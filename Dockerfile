FROM ruby:3.4-alpine

WORKDIR /app
RUN apk add --no-cache tzdata
COPY Gemfile Gemfile.lock /app/
RUN bundle install
COPY bin/automations /app/bin/automations
COPY lib/ /app/lib/
RUN chmod +x /app/bin/automations

ENTRYPOINT ["/app/bin/automations"]
