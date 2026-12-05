# Runs every minute (config/recurring.yml) and gives back the stock of every
# checkout that was not paid in time. See docs/adr/0002 for why this is one
# recurring sweep and not a job scheduled per checkout.
#
# A reservation that belongs to an order goes through Order#expire!, which
# cancels the PaymentIntent before releasing the stock. If Stripe cannot be
# reached the order is skipped and the next run tries again.
class ReleaseExpiredReservationsJob < ApplicationJob
  queue_as :default

  def perform
    now = Time.current
    released = Reservation.expired(now).includes(:order).find_each.count do |reservation|
      reservation.order ? expire(reservation.order) : reservation.release!(now:)
    end
    Rails.logger.info("Released #{released} expired reservation(s)") if released.positive?
  end

  private

  def expire(order)
    order.expire!
  rescue PaymentGateway::Unavailable, PaymentGateway::NotConfigured => error
    Rails.logger.warn("Order #{order.id} not expired yet: #{error.message}")
    false
  end
end
