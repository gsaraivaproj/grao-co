module LogCapture
  # Everything every logger writes (requests, SQL, jobs, the app) goes through
  # Rails.logger, so a second sink on it sees all of it.
  def capture_log(level)
    output = StringIO.new
    sink = ActiveSupport::Logger.new(output, level:)
    Rails.logger.broadcast_to(sink)
    yield
    output.string
  ensure
    Rails.logger.stop_broadcasting_to(sink)
  end
end

RSpec.configure do |config|
  config.include LogCapture
end
