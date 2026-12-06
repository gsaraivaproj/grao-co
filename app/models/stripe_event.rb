# A Stripe event as the shop received it. The row is keyed by Stripe's event
# id, so a redelivery (Stripe retries until it gets a 2xx, and may deliver
# twice anyway) finds the existing row instead of acting a second time.
#
# Only the facts the shop acts on are kept (see .facts_from): the PaymentIntent
# id, the card brand and last four digits, a decline message, refund flags.
# Billing details and everything else in the payload are dropped on arrival.
class StripeEvent < ApplicationRecord
  OUTCOMES = %w[applied stale unknown_order ignored].freeze

  validates :stripe_id, :event_type, presence: true
  validates :outcome, inclusion: { in: OUTCOMES }, allow_nil: true

  # Records a verified event and queues it, answering in milliseconds: the
  # work happens in ProcessStripeEventJob. A duplicate of an event that was
  # already processed queues nothing; one that is still unprocessed is queued
  # again (the job does nothing for an event another run already processed),
  # so a lost job is recovered by Stripe's own retry.
  def self.receive(event)
    record = create_or_find_by!(stripe_id: event.fetch("id")) do |new_event|
      new_event.event_type = event.fetch("type")
      new_event.assign_attributes(facts_from(event))
    end
    ProcessStripeEventJob.perform_later(record) unless record.processed?
    record
  end

  def self.facts_from(event)
    object = event.dig("data", "object") || {}
    if event.fetch("type").start_with?("charge.")
      card = object.dig("payment_method_details", "card") || {}
      facts = { "refunded" => object["refunded"] == true, "amount_refunded" => object["amount_refunded"] }
      { payment_intent_id: object["payment_intent"], facts: facts.merge(card_facts(card)) }
    else
      error = object["last_payment_error"] || {}
      card = error.dig("payment_method", "card") || {}
      { payment_intent_id: object["id"], facts: { "failure_message" => error["message"] }.merge(card_facts(card)).compact }
    end
  end

  def self.card_facts(card)
    { "card_brand" => card["brand"], "card_last4" => card["last4"] }.compact
  end
  private_class_method :card_facts

  def processed?
    processed_at.present?
  end
end
