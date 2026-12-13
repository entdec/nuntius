# frozen_string_literal: true

source "https://rubygems.org"

# Declare your gem's dependencies in nuntius.gemspec.
# Bundler will treat runtime dependencies like base dependencies, and
# development dependencies will be added by default to the :development group.
gemspec

# Declare any dependencies that are still in development here instead of in
# your gemspec. These might include edge Rails or gems from your path or
# Git. Remember to move these dependencies to your gemspec before releasing
# your gem to rubygems.org.

# To use a debugger
# gem 'byebug', group: [:development, :test]

git_source(:entdec) { |repo_name| "git@github.com:entdec/#{repo_name}.git" }

gem "mensa", entdec: "mensa"
gem "entdec-view_components", entdec: "view_components"
gem "form_components", entdec: "form_components"

gem "sidekiq"

# Dummy app (test/dummy)
gem "puma"
gem "propshaft"
gem "satis"
gem "tailwindcss-rails", "~> 4.0"
gem "overmind", require: false

# The dummy app imports subscribers with arcie-rails (config.subscribers_import = :arcie)
gem "arcie", git: "git@github.com:tdegrunt/arcie.git"
gem "arcie-rails", git: "git@github.com:tdegrunt/arcie-rails.git", branch: "import-targets"

group :test do
  gem "vcr", "~> 6.0", require: false
  gem "webmock", "~> 3.3", require: false
  gem "minitest-mock"
end

group :development, :test do
  gem "rubocop", require: false
  gem "standard", require: false
  gem "rubocop-rails", require: false
  gem "ruby-lsp", require: false
  gem "ruby-lsp-rails", require: false
end

gem "debug"

source "https://rubygems.pkg.github.com/entdec" do
  gem "shipkit"
end
