# Development keeps Solid Queue in its own database with `schema_dump: false`
# (config/database.yml), so migrating the app never rewrites
# db/queue_schema.rb. The catch: db:prepare then has no schema to load there,
# and a new queue database stays empty, which breaks the jobs, the expiry
# sweep and every Stripe webhook (they enqueue a job). This loads Solid
# Queue's schema into the queue database whenever its tables are missing.
namespace :db do
  namespace :queue do
    desc "Load db/queue_schema.rb into the queue database if its tables are missing"
    task prepare: :load_config do
      tasks = ActiveRecord::Tasks::DatabaseTasks
      db_config = ActiveRecord::Base.configurations.configs_for(env_name: tasks.env, name: "queue")
      next unless db_config # the test environment runs jobs without Solid Queue

      tasks.with_temporary_pool_for_each(env: tasks.env, name: "queue") do |pool|
        next if pool.with_connection { |connection| connection.table_exists?("solid_queue_jobs") }

        tasks.load_schema(db_config, :ruby, Rails.root.join("db/queue_schema.rb").to_s)
        puts "Loaded db/queue_schema.rb into #{db_config.database}"
      end
    end
  end
end

Rake::Task["db:prepare"].enhance { Rake::Task["db:queue:prepare"].invoke }
