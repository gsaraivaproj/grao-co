# Serves the built frontend's index.html (see the Dockerfile) for every page
# URL, so a deep link like /orders/<token> or a reload on /checkout loads the
# app and React Router picks the page; the app shows its own "Not found" page
# for a URL it does not know. The hashed scripts and styles it loads are
# plain files in public/, served before any route is tried.
#
# index.html lives outside public/ on purpose: everything in public/ is cached
# for a year, and this page must be re-checked on every visit so that a
# deploy reaches visitors at once.
class FrontendController < ActionController::API
  class_attribute :index_path, default: Rails.root.join("frontend/dist/index.html")

  def show
    html = File.read(index_path) # under a kilobyte; the OS keeps it in memory
    response.headers["Cache-Control"] = "no-cache"
    render plain: html, content_type: "text/html"
  rescue Errno::ENOENT
    render plain: "The frontend is not built here. In development, open the Vite server (bin/dev prints its URL).",
           status: :not_found
  end
end
