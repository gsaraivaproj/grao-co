# Stock held for one checkout, for TTL. Taking it decrements each variant with
# one conditional UPDATE (stock = stock - n WHERE stock >= n), so the database
# itself decides who gets the last bag and no row stays locked while a buyer
# types their card. A reservation ends once: released (stock goes back) or
# committed (the order was paid). Both are claimed with a conditional UPDATE
# on the reservation row, which is what makes a second release a no-op.
class Reservation < ApplicationRecord
  TTL = 15.minutes

  class InsufficientStock < StandardError
    attr_reader :variant

    def initialize(variant)
      @variant = variant
      super("Not enough stock left for #{variant.sku}")
    end
  end

  has_many :items, class_name: "ReservationItem", dependent: :delete_all, inverse_of: :reservation
  has_one :order, dependent: :restrict_with_exception

  scope :active, -> { where(released_at: nil, committed_at: nil) }
  scope :expired, ->(now = Time.current) { active.where(expires_at: ..now) }

  # quantities: { variant_id => quantity }. All or nothing: if any variant is
  # short, the transaction rolls back every decrement already made and
  # InsufficientStock names the variant that ran out.
  def self.take!(quantities, ttl: TTL)
    raise ArgumentError, "nothing to reserve" if quantities.empty?

    transaction do
      now = Time.current
      reservation = create!(expires_at: now + ttl)
      # Always in variant id order, so two checkouts sharing variants take their
      # row locks in the same order and cannot deadlock each other.
      quantities.sort.each do |variant_id, quantity|
        taken = Variant.where(id: variant_id).where("stock >= ?", quantity)
                       .update_all([ "stock = stock - ?, updated_at = ?", quantity, now ])
        raise InsufficientStock, Variant.find(variant_id) if taken.zero?
      end
      ReservationItem.insert_all!(
        quantities.map { |variant_id, quantity| { reservation_id: reservation.id, variant_id:, quantity: } }
      )
      reservation
    end
  end

  def active?
    released_at.nil? && committed_at.nil?
  end

  # Gives the stock back. True only for the call that did it: a second call, a
  # concurrent sweep or a committed reservation gets false and changes nothing.
  def release!(now: Time.current)
    released = self.class.transaction do
      claimed = claim(released_at: now)
      if claimed
        items.sort_by(&:variant_id).each do |item|
          Variant.where(id: item.variant_id).update_all([ "stock = stock + ?, updated_at = ?", item.quantity, now ])
        end
      end
      claimed
    end
    reload
    released
  end

  # The order was paid: the stock stays taken and the sweep will skip it.
  def commit!(now: Time.current)
    committed = claim(committed_at: now)
    reload
    committed
  end

  private

  # One UPDATE that only matches while the reservation is still active. Two
  # callers racing both run it; PostgreSQL lets one through and the other
  # re-checks the WHERE after the first commits and matches nothing.
  def claim(timestamps)
    self.class.active.where(id:).update_all(timestamps.merge(updated_at: timestamps.values.first)) == 1
  end
end
