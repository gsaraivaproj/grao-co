# Applies a recorded Stripe event. The claim (processed_at set only where it
# is still NULL), the order changes and the outcome commit together: if
# anything raises, all of it rolls back and the job is retried; if two copies
# run, the second finds the event claimed and does nothing.
class ProcessStripeEventJob < ApplicationJob
  queue_as :default

  retry_on StandardError, wait: :polynomially_longer, attempts: 5

  def perform(event)
    StripeEvent.transaction do
      claimed = StripeEvent.where(id: event.id, processed_at: nil).update_all(processed_at: Time.current) == 1
      next unless claimed

      event.update!(outcome: StripeEventHandler.call(event))
    end
  end
end
