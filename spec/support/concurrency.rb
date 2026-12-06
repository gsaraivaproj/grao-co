# Specs tagged `concurrency: true` run real threads, each on its own database
# connection, so PostgreSQL decides the races exactly as it would in production.
# They cannot run inside the usual per-example transaction (the threads would
# share it), so they commit for real and the tables are emptied afterwards.
module Concurrency
  # Runs the block in `count` threads that start at the same moment, and
  # returns each thread's result (or the exception it raised).
  def in_parallel(count)
    gate = Queue.new
    threads = Array.new(count) do |index|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          gate.pop
          yield index
        rescue StandardError => error
          error
        end
      end
    end
    count.times { gate << :go }
    threads.map(&:value)
  end
end

RSpec.configure do |config|
  config.include Concurrency, concurrency: true

  config.around(:each, concurrency: true) do |example|
    self.use_transactional_tests = false
    example.run
  ensure
    connection = ActiveRecord::Base.connection
    connection.truncate_tables(*(connection.tables - %w[schema_migrations ar_internal_metadata]))
  end
end
