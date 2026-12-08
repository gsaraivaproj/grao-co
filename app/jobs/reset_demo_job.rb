# Resets the public demo once a day (see DemoReset). It is scheduled every
# minute rather than at a fixed hour because the demo's machine stops when
# nobody visits, often after only a few minutes up: a run at 04:00 would be
# missed on most nights, and even one every ten minutes missed whole visits.
# A check that finds the last reset under a day old costs one query, like the
# expiry sweep that runs every minute anyway. The shop only needs resetting
# while someone is using it, and then it is awake.
class ResetDemoJob < ApplicationJob
  queue_as :default

  def perform
    reset = DemoReset.run_if_due
    Rails.logger.info("Demo reset: #{reset.counts.map { |name, count| "#{name}=#{count}" }.join(" ")}") if reset
  end
end
