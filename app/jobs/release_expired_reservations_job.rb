# Runs every minute (config/recurring.yml) and gives back the stock of every
# checkout that was not paid in time. See docs/adr/0002 for why this is one
# recurring sweep and not a job scheduled per checkout.
class ReleaseExpiredReservationsJob < ApplicationJob
  queue_as :default

  def perform
    now = Time.current
    released = Reservation.expired(now).find_each.count { |reservation| reservation.release!(now:) }
    Rails.logger.info("Released #{released} expired reservation(s)") if released.positive?
  end
end
