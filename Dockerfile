FROM ruby:3.4-alpine

WORKDIR /app
COPY bin/automations /app/bin/automations
COPY lib/ /app/lib/
RUN chmod +x /app/bin/automations

ENTRYPOINT ["/app/bin/automations"]
