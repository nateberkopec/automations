FROM ruby:3.4-alpine

WORKDIR /app
COPY bin/automations /usr/local/bin/automations
COPY lib/ /app/lib/
RUN chmod +x /usr/local/bin/automations

ENTRYPOINT ["automations"]
