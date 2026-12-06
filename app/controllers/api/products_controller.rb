module Api
  class ProductsController < ApplicationController
    DEFAULT_PER_PAGE = 12
    MAX_PER_PAGE = 48

    def index
      products = filtered_products
      total_count = products.count
      page = page_param
      per_page = per_page_param

      render json: {
        products: products.with_variant_summary.order(:name, :id)
                          .offset((page - 1) * per_page).limit(per_page)
                          .map { |product| ProductSerializer.summary(product) },
        meta: {
          page:,
          perPage: per_page,
          totalCount: total_count,
          totalPages: (total_count.to_f / per_page).ceil
        }
      }
    end

    # Looked up by slug, so product URLs stay readable and stable.
    def show
      product = Product.includes(:variants).find_by!(slug: params[:id])
      render json: { product: ProductSerializer.detail(product) }
    end

    private

    def filtered_products
      products = Product.all
      products = products.where(roast: allowed!(:roast, Product::ROASTS)) if params[:roast].present?
      products = products.where(origin: params[:origin]) if params[:origin].present?
      products
    end

    def allowed!(name, values)
      value = params[name].to_s
      return value if values.include?(value)

      raise InvalidParameter, "#{name} must be one of: #{values.join(", ")}"
    end

    def page_param
      positive_integer!(:page, default: 1)
    end

    def per_page_param
      [ positive_integer!(:per_page, default: DEFAULT_PER_PAGE), MAX_PER_PAGE ].min
    end

    def positive_integer!(name, default:)
      return default if params[name].blank?

      value = Integer(params[name], 10, exception: false)
      raise InvalidParameter, "#{name} must be a positive integer" unless value&.positive?

      value
    end
  end
end
