# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_07_100000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "cart_items", force: :cascade do |t|
    t.bigint "cart_id", null: false
    t.bigint "variant_id", null: false
    t.integer "quantity", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cart_id", "variant_id"], name: "index_cart_items_on_cart_id_and_variant_id", unique: true
    t.index ["variant_id"], name: "index_cart_items_on_variant_id"
    t.check_constraint "quantity > 0", name: "cart_items_quantity_positive"
  end

  create_table "carts", force: :cascade do |t|
    t.string "token", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token"], name: "index_carts_on_token", unique: true
  end

  create_table "demo_resets", force: :cascade do |t|
    t.datetime "ran_at", null: false
    t.jsonb "counts", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ran_at"], name: "index_demo_resets_on_ran_at"
  end

  create_table "order_items", force: :cascade do |t|
    t.bigint "order_id", null: false
    t.bigint "variant_id", null: false
    t.string "product_name", null: false
    t.string "product_slug", null: false
    t.string "sku", null: false
    t.string "grind", null: false
    t.integer "weight_grams", null: false
    t.integer "unit_price_cents", null: false
    t.integer "quantity", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["order_id", "variant_id"], name: "index_order_items_on_order_id_and_variant_id", unique: true
    t.index ["variant_id"], name: "index_order_items_on_variant_id"
    t.check_constraint "quantity > 0", name: "order_items_quantity_positive"
    t.check_constraint "unit_price_cents > 0", name: "order_items_price_positive"
  end

  create_table "orders", force: :cascade do |t|
    t.bigint "reservation_id", null: false
    t.bigint "cart_id"
    t.string "status", default: "pending", null: false
    t.string "email", null: false
    t.string "shipping_name", null: false
    t.string "shipping_line1", null: false
    t.string "shipping_line2"
    t.string "shipping_city", null: false
    t.string "shipping_postal_code", null: false
    t.string "shipping_country", null: false
    t.integer "subtotal_cents", null: false
    t.integer "shipping_cents", null: false
    t.integer "total_cents", null: false
    t.string "currency", default: "eur", null: false
    t.string "stripe_payment_intent_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "payment_method_brand"
    t.string "payment_method_last4"
    t.string "failure_message"
    t.datetime "paid_at"
    t.datetime "refunded_at"
    t.string "public_token", null: false
    t.index ["cart_id"], name: "index_orders_on_cart_id"
    t.index ["public_token"], name: "index_orders_on_public_token", unique: true
    t.index ["reservation_id"], name: "index_orders_on_reservation_id", unique: true
    t.index ["stripe_payment_intent_id"], name: "index_orders_on_stripe_payment_intent_id", unique: true
    t.check_constraint "payment_method_last4::text ~ '^[0-9]{4}$'::text", name: "orders_last4_is_four_digits"
    t.check_constraint "status::text = 'pending'::text OR stripe_payment_intent_id IS NOT NULL OR (status::text = ANY (ARRAY['canceled'::character varying, 'expired'::character varying]::text[]))", name: "orders_payment_states_have_intent"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying, 'awaiting_payment'::character varying, 'paid'::character varying, 'failed'::character varying, 'expired'::character varying, 'canceled'::character varying, 'refunded'::character varying]::text[])", name: "orders_status_allowed"
    t.check_constraint "subtotal_cents > 0 AND shipping_cents >= 0", name: "orders_amounts_valid"
    t.check_constraint "total_cents = (subtotal_cents + shipping_cents)", name: "orders_total_adds_up"
  end

  create_table "products", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.string "origin", null: false
    t.string "roast", null: false
    t.string "tasting_notes", default: [], null: false, array: true
    t.text "description", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["origin"], name: "index_products_on_origin"
    t.index ["roast"], name: "index_products_on_roast"
    t.index ["slug"], name: "index_products_on_slug", unique: true
    t.check_constraint "cardinality(tasting_notes) > 0", name: "products_tasting_notes_present"
    t.check_constraint "roast::text = ANY (ARRAY['light'::character varying, 'medium'::character varying, 'dark'::character varying]::text[])", name: "products_roast_allowed"
    t.check_constraint "slug::text ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text", name: "products_slug_format"
  end

  create_table "reservation_items", force: :cascade do |t|
    t.bigint "reservation_id", null: false
    t.bigint "variant_id", null: false
    t.integer "quantity", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["reservation_id", "variant_id"], name: "index_reservation_items_on_reservation_id_and_variant_id", unique: true
    t.index ["variant_id"], name: "index_reservation_items_on_variant_id"
    t.check_constraint "quantity > 0", name: "reservation_items_quantity_positive"
  end

  create_table "reservations", force: :cascade do |t|
    t.datetime "expires_at", null: false
    t.datetime "released_at"
    t.datetime "committed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_reservations_active_on_expires_at", where: "((released_at IS NULL) AND (committed_at IS NULL))"
    t.check_constraint "released_at IS NULL OR committed_at IS NULL", name: "reservations_end_once"
  end

  create_table "stripe_events", force: :cascade do |t|
    t.string "stripe_id", null: false
    t.string "event_type", null: false
    t.string "payment_intent_id"
    t.jsonb "facts", default: {}, null: false
    t.datetime "processed_at"
    t.string "outcome"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["payment_intent_id"], name: "index_stripe_events_on_payment_intent_id"
    t.index ["stripe_id"], name: "index_stripe_events_on_stripe_id", unique: true
  end

  create_table "variants", force: :cascade do |t|
    t.bigint "product_id", null: false
    t.string "sku", null: false
    t.string "grind", null: false
    t.integer "weight_grams", null: false
    t.integer "price_cents", null: false
    t.integer "stock", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id", "grind", "weight_grams"], name: "index_variants_on_product_grind_weight", unique: true
    t.index ["sku"], name: "index_variants_on_sku", unique: true
    t.check_constraint "grind::text = ANY (ARRAY['whole_bean'::character varying, 'filter'::character varying, 'espresso'::character varying]::text[])", name: "variants_grind_allowed"
    t.check_constraint "price_cents > 0", name: "variants_price_positive"
    t.check_constraint "stock >= 0", name: "variants_stock_not_negative"
    t.check_constraint "weight_grams > 0", name: "variants_weight_positive"
  end

  add_foreign_key "cart_items", "carts", on_delete: :cascade
  add_foreign_key "cart_items", "variants", on_delete: :restrict
  add_foreign_key "order_items", "orders", on_delete: :cascade
  add_foreign_key "order_items", "variants", on_delete: :restrict
  add_foreign_key "orders", "carts", on_delete: :nullify
  add_foreign_key "orders", "reservations", on_delete: :restrict
  add_foreign_key "reservation_items", "reservations", on_delete: :cascade
  add_foreign_key "reservation_items", "variants", on_delete: :restrict
  add_foreign_key "variants", "products", on_delete: :restrict
end
