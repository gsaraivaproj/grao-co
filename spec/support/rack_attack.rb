# The rate limits are on in tests, as in production, but each example starts
# with fresh counters: the whole suite comes from one address and would
# otherwise run into them.
RSpec.configure do |config|
  config.before { Rack::Attack.reset! }
end
