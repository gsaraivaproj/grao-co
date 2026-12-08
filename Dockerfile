# syntax=docker/dockerfile:1
# check=error=true;skip=SecretsUsedInArgOrEnv
# (the only build argument with KEY in its name is the publishable key, which is public)

# The production image (Fly.io, see fly.toml): the Rails API, with the React
# frontend built into it so that Rails serves both from one origin (ADR-0001).
# fly deploy builds it with the Stripe publishable key as a build argument:
#   fly deploy --build-arg VITE_STRIPE_PUBLISHABLE_KEY=pk_test_...
# It is the only Stripe value the browser sees, and it is public by design.

# Keep these in step with .tool-versions.
ARG RUBY_VERSION=3.4.9
ARG NODE_VERSION=26.8.1

# Builds the frontend: type-checks it and writes the bundle to /frontend/dist.
FROM docker.io/library/node:$NODE_VERSION-slim AS frontend
WORKDIR /frontend
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci
COPY frontend/ ./
ARG VITE_STRIPE_PUBLISHABLE_KEY=""
ENV VITE_API_BASE_URL=/api \
    VITE_STRIPE_PUBLISHABLE_KEY=$VITE_STRIPE_PUBLISHABLE_KEY
RUN npm run build

FROM docker.io/library/ruby:$RUBY_VERSION-slim AS base

# Rails app lives here
WORKDIR /rails

# Install base packages
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y curl libjemalloc2 postgresql-client && \
    ln -s /usr/lib/$(uname -m)-linux-gnu/libjemalloc.so.2 /usr/local/lib/libjemalloc.so && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# Set production environment variables and enable jemalloc for reduced memory usage and latency.
ENV RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development:test" \
    LD_PRELOAD="/usr/local/lib/libjemalloc.so"

# Throw-away build stage to reduce size of final image
FROM base AS build

# Install packages needed to build gems
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential git libpq-dev libyaml-dev pkg-config && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# Install application gems
COPY vendor/* ./vendor/
COPY Gemfile Gemfile.lock ./

RUN bundle install && \
    rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git && \
    # -j 1 disable parallel compilation to avoid a QEMU bug: https://github.com/rails/bootsnap/issues/495
    bundle exec bootsnap precompile -j 1 --gemfile

# Copy application code
COPY . .

# The built frontend: its files go to public/, which Rails serves as static
# files, except index.html, which FrontendController serves without the
# year-long cache public/ gets. The frontend's sources stay out of the image.
COPY --from=frontend /frontend/dist /tmp/frontend-dist
RUN rm -rf frontend && mkdir -p frontend/dist && \
    mv /tmp/frontend-dist/index.html frontend/dist/index.html && \
    cp -R /tmp/frontend-dist/. public/ && \
    rm -rf /tmp/frontend-dist

# Precompile bootsnap code for faster boot times.
# -j 1 disable parallel compilation to avoid a QEMU bug: https://github.com/rails/bootsnap/issues/495
RUN bundle exec bootsnap precompile -j 1 app/ lib/

# Final stage for app image
FROM base

# Run and own only the runtime files as a non-root user for security
RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash
USER 1000:1000

# Copy built artifacts: gems, application
COPY --chown=rails:rails --from=build "${BUNDLE_PATH}" "${BUNDLE_PATH}"
COPY --chown=rails:rails --from=build /rails /rails

ENTRYPOINT ["/rails/bin/docker-entrypoint"]

# Thruster (gzip, static file caching) listens on HTTP_PORT and passes the
# rest to Puma. Port 8080, not 80: the app runs as a non-root user.
ENV HTTP_PORT=8080
EXPOSE 8080
CMD ["./bin/thrust", "./bin/rails", "server"]
